-- Loads the monthly budget with MERGE: new rows are inserted, changed amounts updated.
CREATE PROCEDURE dwh.usp_load_fct_budget
    @batch_id INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @log_id INT, @rows INT;
    EXEC etl.usp_log_start @batch_id, N'load fct_budget', N'dwh.fct_budget', @log_id OUTPUT;

    BEGIN TRY
        BEGIN TRANSACTION;

        DECLARE @changes TABLE (merge_action NVARCHAR(10));

        MERGE dwh.fct_budget AS target
        USING (
            SELECT
                b.budget_year * 10000 + b.budget_month * 100 + 1 AS month_key,
                ISNULL(a.account_key, -1)                         AS account_key,
                ISNULL(cc.cost_center_key, -1)                    AS cost_center_key,
                SUM(b.amount_huf)                                 AS amount_huf
            FROM stg.budget AS b
            LEFT JOIN dwh.dim_account AS a
                ON a.account_code = b.account_code
            LEFT JOIN dwh.dim_cost_center AS cc
                ON  cc.cost_center_code = b.cost_center_code
                AND DATEFROMPARTS(b.budget_year, b.budget_month, 1) BETWEEN cc.valid_from AND cc.valid_to
                AND cc.cost_center_key > 0
            GROUP BY b.budget_year, b.budget_month, a.account_key, cc.cost_center_key
        ) AS source
            ON  target.month_key       = source.month_key
            AND target.account_key     = source.account_key
            AND target.cost_center_key = source.cost_center_key
        WHEN MATCHED AND target.amount_huf <> source.amount_huf THEN
            UPDATE SET amount_huf = source.amount_huf, load_batch_id = @batch_id
        WHEN NOT MATCHED BY TARGET THEN
            INSERT (month_key, account_key, cost_center_key, amount_huf, load_batch_id)
            VALUES (source.month_key, source.account_key, source.cost_center_key, source.amount_huf, @batch_id)
        OUTPUT $action INTO @changes (merge_action);

        SET @rows = (SELECT COUNT(*) FROM @changes);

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
