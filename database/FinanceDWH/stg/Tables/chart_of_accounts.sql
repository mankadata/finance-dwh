-- Chart of accounts extract (3-level hierarchy).
-- Staging: data lands as-is (all columns nullable, no keys); validation happens in the load to dwh.
CREATE TABLE stg.chart_of_accounts
(
    account_code         VARCHAR(10)    NULL,
    account_name         NVARCHAR(100)  NULL,
    account_type         VARCHAR(20)    NULL,
    parent_account_code  VARCHAR(10)    NULL,
    load_batch_id        INT            NULL,
    source_file          NVARCHAR(400)  NULL,
    loaded_at            DATETIME2(3)   NOT NULL CONSTRAINT df_chart_of_accounts_loaded_at DEFAULT (SYSUTCDATETIME())
);