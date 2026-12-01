-- Monthly budget per account and cost center.
-- Staging: data lands as-is (all columns nullable, no keys); validation happens in the load to dwh.
CREATE TABLE stg.budget
(
    budget_year          SMALLINT       NULL,
    budget_month         TINYINT        NULL,
    account_code         VARCHAR(10)    NULL,
    cost_center_code     VARCHAR(10)    NULL,
    amount_huf           DECIMAL(19, 2) NULL,
    load_batch_id        INT            NULL,
    source_file          NVARCHAR(400)  NULL,
    loaded_at            DATETIME2(3)   NOT NULL CONSTRAINT df_budget_loaded_at DEFAULT (SYSUTCDATETIME())
);