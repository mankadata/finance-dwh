-- Cost centers with full history: SCD type 2.
-- A change in name, department, manager or status closes the current row (valid_to)
-- and inserts a new version. Facts point to the version valid on the posting date.
CREATE TABLE dwh.dim_cost_center
(
    cost_center_key   INT            IDENTITY(1, 1) NOT NULL,
    cost_center_code  VARCHAR(10)    NOT NULL,
    cost_center_name  NVARCHAR(100)  NOT NULL,
    department        NVARCHAR(100)  NULL,
    manager_name      NVARCHAR(100)  NULL,
    is_active         BIT            NOT NULL,
    row_hash          VARBINARY(32)  NOT NULL,  -- SHA2_256 of the tracked attributes
    valid_from        DATE           NOT NULL,
    valid_to          DATE           NOT NULL CONSTRAINT df_dim_cost_center_valid_to DEFAULT ('9999-12-31'),
    is_current        BIT            NOT NULL CONSTRAINT df_dim_cost_center_is_current DEFAULT (1),
    CONSTRAINT pk_dim_cost_center PRIMARY KEY CLUSTERED (cost_center_key),
    CONSTRAINT uq_dim_cost_center_version UNIQUE (cost_center_code, valid_from),
    CONSTRAINT ck_dim_cost_center_validity CHECK (valid_to >= valid_from)
);
GO

-- Exactly one current version per cost center.
CREATE UNIQUE NONCLUSTERED INDEX ux_dim_cost_center_current
    ON dwh.dim_cost_center (cost_center_code)
    WHERE is_current = 1;
