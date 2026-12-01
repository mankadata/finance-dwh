# Performance tuning case studies

Test data: `perf.gl_entries`, 10 million general ledger lines (200 x the generated ledger),
created by `00_setup_big_table.sql` on the DEV SQL Server 2025. Every measurement runs on a
cold cache (`CHECKPOINT; DBCC DROPCLEANBUFFERS`) with `SET STATISTICS IO, TIME ON`.

| # | Case | Step | Logical reads | CPU time (ms) | Elapsed (ms) | Plan |
|---|---|---|---:|---:|---:|---|
| 1 | Covering index | A no index | 90,839 | 2,016 | 6,004 | Clustered index scan, parallel; missing index hint (impact 98%) |
| 1 | Covering index | B index on filter columns | 68,394 | 118 | 326 | Index seek + key lookup (21.8K lookups, 100% of cost) |
| 1 | Covering index | C covering index (INCLUDE) | 97 | 12 | 13 | Index seek only |
| 2 | SARGability | 2a YEAR() / MONTH() on the column | … | … | 2,488 | Index scan, parallel; estimate 607.5K vs 432.4K actual |
| 2 | SARGability | 2b date range | … | … | 152 | Index seek, exact estimate, auto-parameterised |
| 2 | Implicit conversion | 2c NVARCHAR value | 45,429 | 3,645 | 3,982 | Index scan + CONVERT_IMPLICIT warning |
| 2 | Implicit conversion | 2d VARCHAR value | 19 | 1 | 10 | Index seek + 5 key lookups |
| 3 | Columnstore | A rowstore | | | | Clustered index scan, row mode |
| 3 | Columnstore | B columnstore | | | | Columnstore index scan, batch mode |

## Findings

**1. Covering index.** Without an index the query read the whole 10M row table (90,839 pages)
to return 12 rows. An index on the filter columns turned the scan into a seek, but every one of
the 21,800 matching rows still needed a key lookup into the table for `amount_huf`, so reads
only dropped to 68,394. Adding `amount_huf` as an INCLUDE column made the index cover the query:
97 reads and 13 ms - 936x fewer reads and 460x faster than the scan. Trade-off: extra storage
and slower writes, so covering indexes are reserved for frequent, important queries.

**2. SARGability.** Wrapping the column in `YEAR()` / `MONTH()` forces SQL Server to evaluate
the function on every row: the whole index is scanned (2.5 s) and the row estimate is wrong
(607K estimated vs 432K actual). The equivalent date range leaves the column untouched, so the
index can seek directly to June (0.15 s, 16x faster) with an exact estimate.

**Implicit conversion.** `document_no` is VARCHAR. Comparing it with an NVARCHAR variable
converts every value of the column (`CONVERT_IMPLICIT`), so the index cannot be used for a seek:
45,429 reads and 4 s. With a VARCHAR variable the same query is an index seek with 19 reads and
10 ms. This is a common real-world problem: applications and ORMs often send strings as NVARCHAR.
Note: the 5 key lookups in 2d are cheap - a key lookup is only a problem when it runs for many
rows (case 1).