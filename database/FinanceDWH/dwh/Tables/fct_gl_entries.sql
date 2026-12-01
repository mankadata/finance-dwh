-- General ledger: transaction fact table, one row per journal line.
-- Grain: journal_id + line_no. Amounts in HUF (local currency) and in the transaction currency.
CREATE TABLE dwh.fct_gl_entries
(
    gl_entry_id       BIGINT         IDENTITY(1, 1) NOT NULL,
    journal_id        VARCHAR(30)    NOT NULL,
    line_no           SMALLINT       NOT NULL,
    posting_date_key  INT            NOT NULL,
    account_key       INT            NOT NULL,
    cost_center_key   INT            NOT NULL,  -- -1 unknown code, -2 not applicable (balance sheet)
    source_system     VARCHAR(10)    NOT NULL,
    document_no       VARCHAR(30)    NULL,
    description       NVARCHAR(200)  NULL,
    debit_huf         DECIMAL(19, 2) NOT NULL,
    credit_huf        DECIMAL(19, 2) NOT NULL,
    amount_huf        AS (debit_huf - credit_huf) PERSISTED,  -- signed: debit +, credit -
    currency          CHAR(3)        NOT NULL,
    amount_tc         DECIMAL(19, 2) NOT NULL,
    entered_at        DATETIME2(3)   NOT NULL,
    is_late_posting   BIT            NOT NULL CONSTRAINT df_fct_gl_entries_is_late DEFAULT (0),
    load_batch_id     INT            NOT NULL,
    CONSTRAINT pk_fct_gl_entries PRIMARY KEY CLUSTERED (gl_entry_id),
    CONSTRAINT uq_fct_gl_entries_line UNIQUE (journal_id, line_no),
    CONSTRAINT fk_fct_gl_entries_date FOREIGN KEY (posting_date_key) REFERENCES dwh.dim_date (date_key),
    CONSTRAINT fk_fct_gl_entries_account FOREIGN KEY (account_key) REFERENCES dwh.dim_account (account_key),
    CONSTRAINT fk_fct_gl_entries_cost_center
        FOREIGN KEY (cost_center_key) REFERENCES dwh.dim_cost_center (cost_center_key),
    CONSTRAINT ck_fct_gl_entries_one_side
        CHECK (debit_huf >= 0 AND credit_huf >= 0 AND (debit_huf = 0 OR credit_huf = 0))
);
