-- Performance lab (DEV only, not part of the database project):
-- a 10 million row copy of the general ledger (200 x the generated data), with no indexes
-- except the clustered primary key. The case studies add indexes step by step.
USE FinanceDWH;
GO
ALTER DATABASE FinanceDWH SET RECOVERY SIMPLE;  -- keep the transaction log small for bulk loads
GO
IF SCHEMA_ID(N'perf') IS NULL EXEC (N'CREATE SCHEMA perf AUTHORIZATION dbo;');
GO
DROP TABLE IF EXISTS perf.gl_entries;
CREATE TABLE perf.gl_entries
(
    gl_entry_id       BIGINT         IDENTITY(1, 1) NOT NULL,
    posting_date      DATE           NOT NULL,
    account_code      VARCHAR(10)    NOT NULL,
    cost_center_code  VARCHAR(10)    NULL,
    source_system     VARCHAR(10)    NOT NULL,
    document_no       VARCHAR(40)    NULL,
    amount_huf        DECIMAL(19, 2) NOT NULL,
    entered_at        DATETIME2(3)   NOT NULL,
    CONSTRAINT pk_perf_gl_entries PRIMARY KEY CLUSTERED (gl_entry_id)
);
GO
-- 200 copies of the ledger; TABLOCK allows minimal logging
INSERT INTO perf.gl_entries WITH (TABLOCK)
    (posting_date, account_code, cost_center_code, source_system, document_no, amount_huf, entered_at)
SELECT
    d.full_date,
    a.account_code,
    NULLIF(cc.cost_center_code, 'N/A-2'),
    f.source_system,
    CONCAT(f.document_no, '-', s.value),
    CAST(f.amount_huf * (0.9 + (s.value % 20) / 100.0) AS DECIMAL(19, 2)),
    f.entered_at
FROM dwh.fct_gl_entries AS f
JOIN dwh.dim_date        AS d  ON d.date_key         = f.posting_date_key
JOIN dwh.dim_account     AS a  ON a.account_key      = f.account_key
JOIN dwh.dim_cost_center AS cc ON cc.cost_center_key = f.cost_center_key
CROSS JOIN GENERATE_SERIES(1, 200) AS s;
GO
SELECT COUNT_BIG(*) AS row_count FROM perf.gl_entries;
