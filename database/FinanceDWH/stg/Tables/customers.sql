-- Customer master extract.
-- Staging: data lands as-is (all columns nullable, no keys); validation happens in the load to dwh.
CREATE TABLE stg.customers
(
    customer_code        VARCHAR(10)    NULL,
    customer_name        NVARCHAR(200)  NULL,
    country_code         CHAR(2)        NULL,
    currency             CHAR(3)        NULL,
    payment_terms_days   SMALLINT       NULL,
    credit_limit         DECIMAL(19, 2) NULL,
    load_batch_id        INT            NULL,
    source_file          NVARCHAR(400)  NULL,
    loaded_at            DATETIME2(3)   NOT NULL CONSTRAINT df_customers_loaded_at DEFAULT (SYSUTCDATETIME())
);