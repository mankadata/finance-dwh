-- Incremental load of the general ledger fact table.
-- Only lines entered after the last watermark are processed; quarantined journals are skipped.
-- Surrogate keys: account -1 if unknown; cost center = SCD2 version valid on the posting date,
-- -1 if the code is unknown, -2 if the line has no cost center (balance sheet).
CREATE PROCEDURE dwh.usp_load_fct_gl_entries
    @batch_id INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @log_id INT, @rows INT;
    EXEC etl.usp_log_start @batch_id, N'load fct_gl_entries (incremental)', N'dwh.fct_gl_entries', @log_id OUTPUT;

    BEGIN TRY
        BEGIN TRANSACTION;

        DECLARE @watermark DATETIME2(3) = ISNULL(
            (SELECT watermark_value FROM etl.watermark WHERE table_name = N'stg.gl_journal_lines'),
            '1900-01-01');
        DECLARE @new_watermark DATETIME2(3) = (SELECT MAX(created_at) FROM stg.gl_journal_lines);

        INSERT INTO dwh.fct_gl_entries
            (journal_id, line_no, posting_date_key, account_key, cost_center_key, source_system,
             document_no, description, debit_huf, credit_huf, currency, amount_tc, entered_at,
             is_late_posting, load_batch_id)
        SELECT
            g.journal_id,
            g.line_no,
            CONVERT(INT, CONVERT(CHAR(8), g.posting_date, 112)),
            ISNULL(a.account_key, -1),
            CASE WHEN g.cost_center_code IS NULL THEN -2 ELSE ISNULL(cc.cost_center_key, -1) END,
            g.source_system,
            g.document_no,
            g.description,
            g.debit_huf,
            g.credit_huf,
            g.currency,
            g.amount_tc,
            g.created_at,
            CASE WHEN g.created_at >= DATEADD(DAY, 5, DATEADD(DAY, 1, EOMONTH(g.posting_date))) THEN 1 ELSE 0 END,
            @batch_id
        FROM stg.gl_journal_lines AS g
        LEFT JOIN dwh.dim_account AS a
            ON a.account_code = g.account_code
        LEFT JOIN dwh.dim_cost_center AS cc
            ON  cc.cost_center_code = g.cost_center_code
            AND g.posting_date BETWEEN cc.valid_from AND cc.valid_to
            AND cc.cost_center_key > 0
        WHERE g.created_at > @watermark
          AND NOT EXISTS (
              SELECT 1 FROM dq.quarantine_gl_journal_lines AS q
              WHERE q.journal_id = g.journal_id AND q.batch_id = @batch_id)
          AND NOT EXISTS (  -- re-runnable: never insert the same line twice
              SELECT 1 FROM dwh.fct_gl_entries AS f
              WHERE f.journal_id = g.journal_id AND f.line_no = g.line_no);
        SET @rows = @@ROWCOUNT;

        -- move the watermark forward
        IF @new_watermark > @watermark
            MERGE etl.watermark AS target
            USING (SELECT N'stg.gl_journal_lines' AS table_name, @new_watermark AS watermark_value) AS source
                ON target.table_name = source.table_name
            WHEN MATCHED THEN
                UPDATE SET watermark_value = source.watermark_value, updated_at = SYSUTCDATETIME()
            WHEN NOT MATCHED THEN
                INSERT (table_name, watermark_value) VALUES (source.table_name, source.watermark_value);

        COMMIT;
        EXEC etl.usp_log_end @log_id, 'Succeeded', @rows;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> 0 ROLLBACK;
        DECLARE @error NVARCHAR(4000) = ERROR_MESSAGE();
        EXEC etl.usp_log_end @log_id, 'Failed', NULL, @error;
        THROW;
    END CATCH;
END;
