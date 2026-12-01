-- Data quality rules. Error = row is rejected (quarantined), Warning = row is loaded and flagged.
CREATE TABLE dq.rules
(
    rule_code    VARCHAR(40)    NOT NULL,
    description  NVARCHAR(200)  NOT NULL,
    severity     VARCHAR(10)    NOT NULL,
    CONSTRAINT pk_rules PRIMARY KEY CLUSTERED (rule_code),
    CONSTRAINT ck_rules_severity CHECK (severity IN ('Error', 'Warning'))
);