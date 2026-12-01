-- Data quality checks on the new journal lines (created after the watermark) and on vendor invoices.
-- Every finding goes to dq.issue_log. Journals that break an Error rule are quarantined
-- (all their lines) and the fact load skips them. Warning rules only log.
CREATE PROCEDURE dq.usp_check_gl_journal_lines
    @batch_id INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @log_id INT, @rows INT;
    EXEC etl.usp_log_start @batch_id, N'data quality checks', N'stg.gl_journal_lines', @log_id OUTPUT;

    BEGIN TRY
        BEGIN TRANSACTION;

        DECLARE @watermark DATETIME2(3) = ISNULL(
            (SELECT watermark_value FROM etl.watermark WHERE table_name = N'stg.gl_journal_lines'),
            '1900-01-01');

        DROP TABLE IF EXISTS #new_lines;
        SELECT journal_id, line_no, posting_date, account_code, cost_center_code,
               debit_huf, credit_huf, created_at
        INTO #new_lines
        FROM stg.gl_journal_lines
        WHERE created_at > @watermark;

        DECLARE @issues TABLE (
            rule_code     VARCHAR(40),
            source_table  NVARCHAR(128),
            business_key  NVARCHAR(100),
            details       NVARCHAR(400)
        );

        -- Error: journal debits <> credits
        INSERT INTO @issues
        SELECT 'GL_UNBALANCED', N'stg.gl_journal_lines', journal_id,
               CONCAT(N'debit - credit = ', SUM(debit_huf) - SUM(credit_huf))
        FROM #new_lines
        GROUP BY journal_id
        HAVING SUM(debit_huf) <> SUM(credit_huf);

        -- Error: account not in the chart of accounts (or not a posting account)
        INSERT INTO @issues
        SELECT DISTINCT 'GL_UNKNOWN_ACCOUNT', N'stg.gl_journal_lines', n.journal_id,
               CONCAT(N'account ', n.account_code)
        FROM #new_lines AS n
        WHERE NOT EXISTS (
            SELECT 1 FROM dwh.dim_account AS a
            WHERE a.account_code = n.account_code AND a.is_posting = 1);

        -- Warning: cost center code does not exist
        INSERT INTO @issues
        SELECT 'GL_UNKNOWN_COST_CENTER', N'stg.gl_journal_lines', CONCAT(n.journal_id, N'/', n.line_no),
               CONCAT(N'cost center ', n.cost_center_code)
        FROM #new_lines AS n
        WHERE n.cost_center_code IS NOT NULL
          AND NOT EXISTS (SELECT 1 FROM dwh.dim_cost_center AS c WHERE c.cost_center_code = n.cost_center_code);

        -- Warning: cost center was inactive on the posting date (SCD2 version valid on that day)
        INSERT INTO @issues
        SELECT 'GL_CLOSED_COST_CENTER', N'stg.gl_journal_lines', CONCAT(n.journal_id, N'/', n.line_no),
               CONCAT(N'cost center ', n.cost_center_code, N' inactive on ', n.posting_date)
        FROM #new_lines AS n
        JOIN dwh.dim_cost_center AS c
            ON  c.cost_center_code = n.cost_center_code
            AND n.posting_date BETWEEN c.valid_from AND c.valid_to
        WHERE c.is_active = 0;

        -- Warning: entered after the period was closed (close = 5th day of the next month)
        INSERT INTO @issues
        SELECT DISTINCT 'GL_LATE_POSTING', N'stg.gl_journal_lines', journal_id,
               CONCAT(N'posted ', posting_date, N', entered ', CONVERT(CHAR(10), created_at, 23))
        FROM #new_lines
        WHERE created_at >= DATEADD(DAY, 5, DATEADD(DAY, 1, EOMONTH(posting_date)));

        -- Warning: same vendor, invoice number and amount entered more than once
        INSERT INTO @issues
        SELECT 'AP_DUPLICATE_INVOICE', N'stg.ap_invoices', d.document_no,
               CONCAT(N'vendor invoice ', d.vendor_invoice_no, N' already entered as ', d.first_document_no)
        FROM (
            SELECT document_no, vendor_invoice_no,
                   FIRST_VALUE(document_no) OVER (
                       PARTITION BY vendor_code, vendor_invoice_no, gross_amount_tc ORDER BY document_no) AS first_document_no,
                   ROW_NUMBER() OVER (
                       PARTITION BY vendor_code, vendor_invoice_no, gross_amount_tc ORDER BY document_no) AS copy_no
            FROM stg.ap_invoices
        ) AS d
        WHERE d.copy_no > 1;

        INSERT INTO dq.issue_log (batch_id, rule_code, source_table, business_key, details)
        SELECT @batch_id, rule_code, source_table, business_key, details
        FROM @issues;
        SET @rows = @@ROWCOUNT;

        -- Quarantine every line of the journals that broke an Error rule (severity comes from dq.rules)
        INSERT INTO dq.quarantine_gl_journal_lines
            (batch_id, rule_code, journal_id, line_no, posting_date, account_code, cost_center_code, debit_huf, credit_huf)
        SELECT @batch_id, e.rule_code, n.journal_id, n.line_no, n.posting_date, n.account_code,
               n.cost_center_code, n.debit_huf, n.credit_huf
        FROM #new_lines AS n
        JOIN (
            SELECT i.business_key AS journal_id, MIN(i.rule_code) AS rule_code
            FROM @issues AS i
            JOIN dq.rules AS r ON r.rule_code = i.rule_code
            WHERE r.severity = 'Error' AND i.source_table = N'stg.gl_journal_lines'
            GROUP BY i.business_key
        ) AS e ON e.journal_id = n.journal_id;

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
