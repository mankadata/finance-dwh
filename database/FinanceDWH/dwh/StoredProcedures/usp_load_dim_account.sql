-- Loads the chart of accounts: SCD type 1 with MERGE (insert new, update changed).
CREATE PROCEDURE dwh.usp_load_dim_account
    @batch_id INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @log_id INT, @rows INT;
    EXEC etl.usp_log_start @batch_id, N'load dim_account', N'dwh.dim_account', @log_id OUTPUT;

    BEGIN TRY
        BEGIN TRANSACTION;

        DECLARE @changes TABLE (merge_action NVARCHAR(10));

        MERGE dwh.dim_account AS target
        USING (
            SELECT
                account_code,
                account_name,
                account_type,
                parent_account_code,
                CASE LEN(account_code) WHEN 1 THEN 1 WHEN 2 THEN 2 ELSE 3 END AS account_level,
                CASE WHEN LEN(account_code) = 4 THEN 1 ELSE 0 END             AS is_posting
            FROM stg.chart_of_accounts
            WHERE account_code IS NOT NULL
        ) AS source
            ON target.account_code = source.account_code
        WHEN MATCHED AND (
               target.account_name        IS DISTINCT FROM source.account_name
            OR target.account_type        IS DISTINCT FROM source.account_type
            OR target.parent_account_code IS DISTINCT FROM source.parent_account_code
        ) THEN
            UPDATE SET
                account_name        = source.account_name,
                account_type        = source.account_type,
                parent_account_code = source.parent_account_code,
                account_level       = source.account_level,
                is_posting          = source.is_posting,
                updated_at          = SYSUTCDATETIME()
        WHEN NOT MATCHED BY TARGET THEN
            INSERT (account_code, account_name, account_type, parent_account_code, account_level, is_posting)
            VALUES (source.account_code, source.account_name, source.account_type,
                    source.parent_account_code, source.account_level, source.is_posting)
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
