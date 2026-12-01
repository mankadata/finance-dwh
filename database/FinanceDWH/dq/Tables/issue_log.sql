-- Every data quality finding: which rule, which run, which business key.
CREATE TABLE dq.issue_log
(
    issue_id      BIGINT         IDENTITY(1, 1) NOT NULL,
    batch_id      INT            NOT NULL,
    rule_code     VARCHAR(40)    NOT NULL,
    source_table  NVARCHAR(128)  NOT NULL,
    business_key  NVARCHAR(100)  NOT NULL,
    details       NVARCHAR(400)  NULL,
    detected_at   DATETIME2(3)   NOT NULL CONSTRAINT df_issue_log_detected_at DEFAULT (SYSUTCDATETIME()),
    CONSTRAINT pk_issue_log PRIMARY KEY CLUSTERED (issue_id),
    CONSTRAINT fk_issue_log_rule FOREIGN KEY (rule_code) REFERENCES dq.rules (rule_code)
);