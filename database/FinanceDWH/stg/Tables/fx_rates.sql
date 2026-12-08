-- Daily ECB reference rates from the ECB Data Portal API (finance-dwh fx): 1 EUR = rate_per_eur units.
-- Staging: data lands as-is (all columns nullable, no keys); validation happens in the load to dwh.
CREATE TABLE stg.fx_rates
(
    rate_date            DATE           NULL,
    currency             CHAR(3)        NULL,
    rate_per_eur         DECIMAL(12, 4) NULL,
    load_batch_id        INT            NULL,
    source_file          NVARCHAR(400)  NULL,
    loaded_at            DATETIME2(3)   NOT NULL CONSTRAINT df_fx_rates_loaded_at DEFAULT (SYSUTCDATETIME())
);
