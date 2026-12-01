-- General ledger journal lines.
-- Staging: data lands as-is (all columns nullable, no keys); validation happens in the load to dwh.
CREATE TABLE stg.gl_journal_lines
(
    journal_id           VARCHAR(30)    NULL,
    line_no              SMALLINT       NULL,
    posting_date         DATE           NULL,
    document_no          VARCHAR(30)    NULL,
    source_system        VARCHAR(10)    NULL,
    account_code         VARCHAR(10)    NULL,
    cost_center_code     VARCHAR(10)    NULL,
    debit_huf            DECIMAL(19, 2) NULL,
    credit_huf           DECIMAL(19, 2) NULL,
    currency             CHAR(3)        NULL,
    amount_tc            DECIMAL(19, 2) NULL,
    description          NVARCHAR(200)  NULL,
    created_at           DATETIME2(3)   NULL,
    load_batch_id        INT            NULL,
    source_file          NVARCHAR(400)  NULL,
    loaded_at            DATETIME2(3)   NOT NULL CONSTRAINT df_gl_journal_lines_loaded_at DEFAULT (SYSUTCDATETIME())
);