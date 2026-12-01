-- Case study 2: SARGability (Search ARGument ABLE predicates)
-- A function on the column or a data type mismatch prevents an index seek.
USE FinanceDWH;
SET STATISTICS IO, TIME ON;

CREATE INDEX ix_perf_gl_posting_date ON perf.gl_entries (posting_date) INCLUDE (amount_huf);
CREATE INDEX ix_perf_gl_document_no  ON perf.gl_entries (document_no);

-- 2a NOT sargable: the function runs on every row -> index SCAN
CHECKPOINT; DBCC DROPCLEANBUFFERS;
SELECT SUM(amount_huf) AS june_2025
FROM perf.gl_entries
WHERE YEAR(posting_date) = 2025 AND MONTH(posting_date) = 6;

-- 2b sargable: the column is left untouched, the range is computed once -> index SEEK
CHECKPOINT; DBCC DROPCLEANBUFFERS;
SELECT SUM(amount_huf) AS june_2025
FROM perf.gl_entries
WHERE posting_date >= '2025-06-01' AND posting_date < '2025-07-01';

-- 2c implicit conversion: document_no is VARCHAR, the literal is NVARCHAR (N'...')
-- -> CONVERT_IMPLICIT on the column, index SCAN (look for the warning in the execution plan)
DECLARE @doc NVARCHAR(40) = (SELECT TOP (1) document_no FROM perf.gl_entries WHERE gl_entry_id = 5000000);
CHECKPOINT; DBCC DROPCLEANBUFFERS;
SELECT gl_entry_id, amount_huf FROM perf.gl_entries WHERE document_no = @doc;

-- 2d same data type as the column -> index SEEK
DECLARE @doc_varchar VARCHAR(40) = (SELECT TOP (1) document_no FROM perf.gl_entries WHERE gl_entry_id = 5000000);
CHECKPOINT; DBCC DROPCLEANBUFFERS;
SELECT gl_entry_id, amount_huf FROM perf.gl_entries WHERE document_no = @doc_varchar;
