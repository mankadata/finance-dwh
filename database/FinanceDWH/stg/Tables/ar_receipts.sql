-- Customer receipts (cash received).
-- Staging: data lands as-is (all columns nullable, no keys); validation happens in the load to dwh.
CREATE TABLE stg.ar_receipts
(
    receipt_id           VARCHAR(20)    NULL,
    receipt_date         DATE           NULL,
    customer_code        VARCHAR(10)    NULL,
    invoice_no           VARCHAR(30)    NULL,
    currency             CHAR(3)        NULL,
    amount_tc            DECIMAL(19, 2) NULL,
    load_batch_id        INT            NULL,
    source_file          NVARCHAR(400)  NULL,
    loaded_at            DATETIME2(3)   NOT NULL CONSTRAINT df_ar_receipts_loaded_at DEFAULT (SYSUTCDATETIME())
);