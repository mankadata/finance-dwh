-- Vendor master extract.
-- Staging: data lands as-is (all columns nullable, no keys); validation happens in the load to dwh.
CREATE TABLE stg.vendors
(
    vendor_code          VARCHAR(10)    NULL,
    vendor_name          NVARCHAR(200)  NULL,
    country_code         CHAR(2)        NULL,
    currency             CHAR(3)        NULL,
    payment_terms_days   SMALLINT       NULL,
    bank_account         VARCHAR(34)    NULL,
    load_batch_id        INT            NULL,
    source_file          NVARCHAR(400)  NULL,
    loaded_at            DATETIME2(3)   NOT NULL CONSTRAINT df_vendors_loaded_at DEFAULT (SYSUTCDATETIME())
);