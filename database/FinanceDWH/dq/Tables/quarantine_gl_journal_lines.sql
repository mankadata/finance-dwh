-- Journal lines rejected by an Error rule. Kept for investigation and re-processing.
CREATE TABLE dq.quarantine_gl_journal_lines
(
    quarantine_id     BIGINT         IDENTITY(1, 1) NOT NULL,
    batch_id          INT            NOT NULL,
    rule_code         VARCHAR(40)    NOT NULL,
    journal_id        VARCHAR(30)    NULL,
    line_no           SMALLINT       NULL,
    posting_date      DATE           NULL,
    account_code      VARCHAR(10)    NULL,
    cost_center_code  VARCHAR(10)    NULL,
    debit_huf         DECIMAL(19, 2) NULL,
    credit_huf        DECIMAL(19, 2) NULL,
    quarantined_at    DATETIME2(3)   NOT NULL CONSTRAINT df_quarantine_gl_quarantined_at DEFAULT (SYSUTCDATETIME()),
    CONSTRAINT pk_quarantine_gl_journal_lines PRIMARY KEY CLUSTERED (quarantine_id),
    CONSTRAINT fk_quarantine_gl_rule FOREIGN KEY (rule_code) REFERENCES dq.rules (rule_code)
);