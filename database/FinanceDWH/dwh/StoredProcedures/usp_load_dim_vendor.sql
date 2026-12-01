-- Loads vendors: SCD type 1 with MERGE.
CREATE PROCEDURE dwh.usp_load_dim_vendor
    @batch_id INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @log_id INT, @rows INT;
    EXEC etl.usp_log_start @batch_id, N'load dim_vendor', N'dwh.dim_vendor', @log_id OUTPUT;

    BEGIN TRY
        BEGIN TRANSACTION;

        DECLARE @changes TABLE (merge_action NVARCHAR(10));

        MERGE dwh.dim_vendor AS target
        USING (
            SELECT vendor_code, vendor_name, country_code, currency, payment_terms_days, bank_account
            FROM stg.vendors
            WHERE vendor_code IS NOT NULL
        ) AS source
            ON target.vendor_code = source.vendor_code
        WHEN MATCHED AND (
               target.vendor_name        IS DISTINCT FROM source.vendor_name
            OR target.country_code       IS DISTINCT FROM source.country_code
            OR target.currency           IS DISTINCT FROM source.currency
            OR target.payment_terms_days IS DISTINCT FROM source.payment_terms_days
            OR target.bank_account       IS DISTINCT FROM source.bank_account
        ) THEN
            UPDATE SET
                vendor_name        = source.vendor_name,
                country_code       = source.country_code,
                currency           = source.currency,
                payment_terms_days = source.payment_terms_days,
                bank_account       = source.bank_account,
                updated_at         = SYSUTCDATETIME()
        WHEN NOT MATCHED BY TARGET THEN
            INSERT (vendor_code, vendor_name, country_code, currency, payment_terms_days, bank_account)
            VALUES (source.vendor_code, source.vendor_name, source.country_code, source.currency,
                    source.payment_terms_days, source.bank_account)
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
