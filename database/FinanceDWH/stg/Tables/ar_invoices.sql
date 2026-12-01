-- Customer invoices (accounts receivable).
-- Staging: data lands as-is (all columns nullable, no keys); validation happens in the load to dwh.
CREATE TABLE stg.ar_invoices
(
    invoice_no           VARCHAR(30)    NULL,
    customer_code        VARCHAR(10)    NULL,
    invoice_date         DATE           NULL,
    due_date             DATE           NULL,
    currency             CHAR(3)        NULL,
    net_amount_tc        DECIMAL(19, 2) NULL,
    vat_amount_tc        DECIMAL(19, 2) NULL,
    gross_amount_tc      DECIMAL(19, 2) NULL,
    fx_rate              DECIMAL(12, 4) NULL,
    load_batch_id        INT            NULL,
    source_file          NVARCHAR(400)  NULL,
    loaded_at            DATETIME2(3)   NOT NULL CONSTRAINT df_ar_invoices_loaded_at DEFAULT (SYSUTCDATETIME())
);