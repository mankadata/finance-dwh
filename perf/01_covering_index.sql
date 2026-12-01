-- Case study 1: covering index
-- Question: monthly totals of the Rent account (5210) in 2025.
-- Run each step separately and copy the numbers from the Messages tab into perf/README.md.
USE FinanceDWH;
SET STATISTICS IO, TIME ON;

-- Step A - no index: the whole 10M row table is scanned
CHECKPOINT; DBCC DROPCLEANBUFFERS;  -- cold cache for a fair measurement (DEV only!)
SELECT DATEFROMPARTS(YEAR(posting_date), MONTH(posting_date), 1) AS month_start, SUM(amount_huf) AS amount_huf
FROM perf.gl_entries
WHERE account_code = '5210'
  AND posting_date >= '2025-01-01' AND posting_date < '2026-01-01'
GROUP BY DATEFROMPARTS(YEAR(posting_date), MONTH(posting_date), 1);

-- Step B - index on the filter columns: index seek, but a key lookup per row to fetch amount_huf
CREATE INDEX ix_perf_gl_account_date ON perf.gl_entries (account_code, posting_date);

CHECKPOINT; DBCC DROPCLEANBUFFERS;
SELECT DATEFROMPARTS(YEAR(posting_date), MONTH(posting_date), 1) AS month_start, SUM(amount_huf) AS amount_huf
FROM perf.gl_entries
WHERE account_code = '5210'
  AND posting_date >= '2025-01-01' AND posting_date < '2026-01-01'
GROUP BY DATEFROMPARTS(YEAR(posting_date), MONTH(posting_date), 1);

-- Step C - covering index: amount_huf is INCLUDEd, the query is answered from the index alone
CREATE INDEX ix_perf_gl_account_date ON perf.gl_entries (account_code, posting_date)
    INCLUDE (amount_huf) WITH (DROP_EXISTING = ON);

CHECKPOINT; DBCC DROPCLEANBUFFERS;
SELECT DATEFROMPARTS(YEAR(posting_date), MONTH(posting_date), 1) AS month_start, SUM(amount_huf) AS amount_huf
FROM perf.gl_entries
WHERE account_code = '5210'
  AND posting_date >= '2025-01-01' AND posting_date < '2026-01-01'
GROUP BY DATEFROMPARTS(YEAR(posting_date), MONTH(posting_date), 1);
