-- Step 4b: full run of the warehouse load and checks
USE FinanceDWH;

EXEC etl.usp_run_all;

-- Log of the last run
SELECT step_name, status, rows_affected, DATEDIFF(MILLISECOND, started_at, finished_at) AS ms
FROM etl.load_log
WHERE batch_id = (SELECT MAX(batch_id) FROM etl.load_batch)
ORDER BY log_id;

-- Data quality findings - compare with data/source/dq_manifest.json
-- expected: GL_UNBALANCED 41, GL_UNKNOWN_COST_CENTER 52, GL_CLOSED_COST_CENTER 16,
--           GL_LATE_POSTING 33, AP_DUPLICATE_INVOICE 33, AR_UNMATCHED_RECEIPT 22
SELECT rule_code, COUNT(*) AS issues
FROM dq.issue_log
WHERE batch_id = (SELECT MAX(batch_id) FROM etl.load_batch)
GROUP BY rule_code
ORDER BY rule_code;

-- The ledger must balance: sum of all signed amounts = 0
SELECT COUNT(*) AS gl_lines, SUM(amount_huf) AS balance_must_be_zero
FROM dwh.fct_gl_entries;



-- Quarantined journals and lines
SELECT COUNT(DISTINCT journal_id) AS journals, COUNT(*) AS lines
FROM dq.quarantine_gl_journal_lines;-- Data quality findings of the run that loaded the ledger
SELECT rule_code, COUNT(*) AS issues
FROM dq.issue_log
WHERE batch_id = (SELECT MIN(batch_id) FROM dq.issue_log WHERE rule_code = 'GL_UNBALANCED')
GROUP BY rule_code
ORDER BY rule_code;