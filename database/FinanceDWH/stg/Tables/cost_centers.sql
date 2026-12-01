-- Monthly cost center snapshots (input for SCD2).
-- Staging: data lands as-is (all columns nullable, no keys); validation happens in the load to dwh.
CREATE TABLE stg.cost_centers
(
    snapshot_month       CHAR(7)        NULL,
    cost_center_code     VARCHAR(10)    NULL,
    cost_center_name     NVARCHAR(100)  NULL,
    department           NVARCHAR(100)  NULL,
    manager_name         NVARCHAR(100)  NULL,
    is_active            BIT            NULL,
    load_batch_id        INT            NULL,
    source_file          NVARCHAR(400)  NULL,
    loaded_at            DATETIME2(3)   NOT NULL CONSTRAINT df_cost_centers_loaded_at DEFAULT (SYSUTCDATETIME())
);