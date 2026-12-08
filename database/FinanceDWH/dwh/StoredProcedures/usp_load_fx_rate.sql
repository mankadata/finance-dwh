-- Loads the ECB reference rates: MERGE (insert new days, update revised values).
-- Rows without a date, a currency or a positive rate are skipped; the CHECK constraint
-- on dwh.fx_rate would reject them anyway.
CREATE PROCEDURE dwh.usp_load_fx_rate
    @batch_id INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @log_id INT, @rows INT;
    EXEC etl.usp_log_start @batch_id, N'load fx_rate', N'dwh.fx_rate', @log_id OUTPUT;

    BEGIN TRY
        BEGIN TRANSACTION;

        DECLARE @changes TABLE (merge_action NVARCHAR(10));

        MERGE dwh.fx_rate AS target
        USING (
            -- one row per day and currency, even if a file was delivered twice
            SELECT rate_date, currency, MAX(rate_per_eur) AS rate_per_eur
            FROM stg.fx_rates
            WHERE rate_date IS NOT NULL
              AND currency IS NOT NULL
              AND rate_per_eur > 0
            GROUP BY rate_date, currency
        ) AS source
            ON  target.rate_date = source.rate_date
            AND target.currency  = source.currency
        WHEN MATCHED AND target.rate_per_eur <> source.rate_per_eur THEN
            UPDATE SET rate_per_eur = source.rate_per_eur
        WHEN NOT MATCHED BY TARGET THEN
            INSERT (rate_date, currency, rate_per_eur)
            VALUES (source.rate_date, source.currency, source.rate_per_eur)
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
