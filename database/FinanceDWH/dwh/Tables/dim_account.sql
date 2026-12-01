-- Chart of accounts. 3 levels: class (1) -> group (2) -> posting account (3).
-- SCD type 1: changes overwrite the row.
CREATE TABLE dwh.dim_account
(
    account_key          INT            IDENTITY(1, 1) NOT NULL,
    account_code         VARCHAR(10)    NOT NULL,
    account_name         NVARCHAR(100)  NOT NULL,
    account_type         VARCHAR(20)    NOT NULL,
    parent_account_code  VARCHAR(10)    NULL,
    account_level        TINYINT        NOT NULL,
    is_posting           BIT            NOT NULL,  -- journals may only post to level 3
    statement_type       AS (CASE WHEN account_type IN ('Revenue', 'Expense') THEN 'P&L'
                                  WHEN account_type = 'Unknown' THEN 'Unknown'
                                  ELSE 'Balance sheet' END),
    updated_at           DATETIME2(3)   NOT NULL CONSTRAINT df_dim_account_updated_at DEFAULT (SYSUTCDATETIME()),
    CONSTRAINT pk_dim_account PRIMARY KEY CLUSTERED (account_key),
    CONSTRAINT uq_dim_account_code UNIQUE (account_code),
    CONSTRAINT ck_dim_account_type
        CHECK (account_type IN ('Asset', 'Liability', 'Equity', 'Revenue', 'Expense', 'Unknown')),
    CONSTRAINT ck_dim_account_level CHECK (account_level BETWEEN 0 AND 3)
);
