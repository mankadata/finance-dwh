-- Loads customer invoices and receipts. Receipts without a known invoice are logged
-- as data quality issues and not loaded (the foreign key would reject them anyway).
CREATE PROCEDURE dwh.usp_load_fct_ar
    @batch_id INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @log_id INT, @rows INT;
    EXEC etl.usp_log_start @batch_id, N'load fct_ar_invoice + fct_ar_receipt', N'dwh.fct_ar_*', @log_id OUTPUT;

    BEGIN TRY
        BEGIN TRANSACTION;

        INSERT INTO dwh.fct_ar_invoice
            (invoice_no, customer_key, invoice_date_key, due_date_key, currency,
             net_amount_tc, vat_amount_tc, gross_amount_tc, fx_rate, load_batch_id)
        SELECT
            i.invoice_no,
            ISNULL(c.customer_key, -1),
            CONVERT(INT, CONVERT(CHAR(8), i.invoice_date, 112)),
            CONVERT(INT, CONVERT(CHAR(8), i.due_date, 112)),
            i.currency, i.net_amount_tc, i.vat_amount_tc, i.gross_amount_tc, i.fx_rate,
            @batch_id
        FROM stg.ar_invoices AS i
        LEFT JOIN dwh.dim_customer AS c ON c.customer_code = i.customer_code
        WHERE NOT EXISTS (SELECT 1 FROM dwh.fct_ar_invoice AS f WHERE f.invoice_no = i.invoice_no);
        SET @rows = @@ROWCOUNT;

        INSERT INTO dq.issue_log (batch_id, rule_code, source_table, business_key, details)
        SELECT @batch_id, 'AR_UNMATCHED_RECEIPT', N'stg.ar_receipts', r.receipt_id,
               CONCAT(N'invoice ', r.invoice_no, N' not found, amount ', r.amount_tc, N' ', r.currency)
        FROM stg.ar_receipts AS r
        WHERE NOT EXISTS (SELECT 1 FROM dwh.fct_ar_invoice AS f WHERE f.invoice_no = r.invoice_no);

        INSERT INTO dwh.fct_ar_receipt
            (receipt_id, receipt_date_key, customer_key, invoice_no, currency, amount_tc, load_batch_id)
        SELECT
            r.receipt_id,
            CONVERT(INT, CONVERT(CHAR(8), r.receipt_date, 112)),
            ISNULL(c.customer_key, -1),
            r.invoice_no, r.currency, r.amount_tc,
            @batch_id
        FROM stg.ar_receipts AS r
        JOIN dwh.fct_ar_invoice AS f ON f.invoice_no = r.invoice_no
        LEFT JOIN dwh.dim_customer AS c ON c.customer_code = r.customer_code
        WHERE NOT EXISTS (SELECT 1 FROM dwh.fct_ar_receipt AS x WHERE x.receipt_id = r.receipt_id);
        SET @rows += @@ROWCOUNT;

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
