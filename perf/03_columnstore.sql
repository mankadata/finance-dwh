-- Case study 3: columnstore index for analytical queries
-- A report over the whole table: totals per month and account (10M rows -> ~1,000 rows).
USE FinanceDWH;
SET STATISTICS IO, TIME ON;

-- Step A - rowstore: every row is read, row by row
CHECKPOINT; DBCC DROPCLEANBUFFERS;
SELECT YEAR(posting_date) AS year_no, MONTH(posting_date) AS month_no, account_code,
       SUM(amount_huf) AS amount_huf, COUNT_BIG(*) AS lines
FROM perf.gl_entries
GROUP BY YEAR(posting_date), MONTH(posting_date), account_code;

-- A - rowstore 2 version
CHECKPOINT; DBCC DROPCLEANBUFFERS;
SELECT YEAR(posting_date) AS year_no, MONTH(posting_date) AS month_no, account_code,
       SUM(amount_huf) AS amount_huf, COUNT_BIG(*) AS lines
FROM perf.gl_entries
GROUP BY YEAR(posting_date), MONTH(posting_date), account_code
OPTION (IGNORE_NONCLUSTERED_COLUMNSTORE_INDEX);  -- force the rowstore plan for comparison

-- Step B - nonclustered columnstore: only the needed columns, compressed, processed in batches
CREATE NONCLUSTERED COLUMNSTORE INDEX ncci_perf_gl_entries
    ON perf.gl_entries (posting_date, account_code, cost_center_code, amount_huf);

CHECKPOINT; DBCC DROPCLEANBUFFERS;
SELECT YEAR(posting_date) AS year_no, MONTH(posting_date) AS month_no, account_code,
       SUM(amount_huf) AS amount_huf, COUNT_BIG(*) AS lines
FROM perf.gl_entries
GROUP BY YEAR(posting_date), MONTH(posting_date), account_code;
