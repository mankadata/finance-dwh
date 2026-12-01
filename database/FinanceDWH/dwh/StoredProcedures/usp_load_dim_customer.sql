-- Loads customers: SCD type 1 with MERGE.
CREATE PROCEDURE dwh.usp_load_dim_customer
    @batch_id INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @log_id INT, @rows INT;
    EXEC etl.usp_log_start @batch_id, N'load dim_customer', N'dwh.dim_customer', @log_id OUTPUT;

    BEGIN TRY
        BEGIN TRANSACTION;

        DECLARE @changes TABLE (merge_action NVARCHAR(10));

        MERGE dwh.dim_customer AS target
        USING (
            SELECT customer_code, customer_name, country_code, currency, payment_terms_days, credit_limit
            FROM stg.customers
            WHERE customer_code IS NOT NULL
        ) AS source
            ON target.customer_code = source.customer_code
        WHEN MATCHED AND (
               target.customer_name      IS DISTINCT FROM source.customer_name
            OR target.country_code       IS DISTINCT FROM source.country_code
            OR target.currency           IS DISTINCT FROM source.currency
            OR target.payment_terms_days IS DISTINCT FROM source.payment_terms_days
            OR target.credit_limit       IS DISTINCT FROM source.credit_limit
        ) THEN
            UPDATE SET
                customer_name      = source.customer_name,
                country_code       = source.country_code,
                currency           = source.currency,
                payment_terms_days = source.payment_terms_days,
                credit_limit       = source.credit_limit,
                updated_at         = SYSUTCDATETIME()
        WHEN NOT MATCHED BY TARGET THEN
            INSERT (customer_code, customer_name, country_code, currency, payment_terms_days, credit_limit)
            VALUES (source.customer_code, source.customer_name, source.country_code, source.currency,
                    source.payment_terms_days, source.credit_limit)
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
