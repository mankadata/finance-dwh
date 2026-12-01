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
| 3 | Columnstore | A rowstore (narrowest covering index) | 43,248 | 15,348 | 8,354 | Index scan of ix_perf_gl_account_date, row mode; partial hash aggregate → repartition → sort → stream aggregate |
| 3 | Columnstore | B nonclustered columnstore | 0 (+12,914 LOB) | 2,806 | 1,851 | Columnstore index scan, batch mode (17,397 batches of ~590 rows), 11 segments; single hash aggregate |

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

### 3. Columnstore and batch mode

A full-table aggregation over 10.2M ledger lines (monthly totals per account) was measured
cold-cache (`CHECKPOINT; DBCC DROPCLEANBUFFERS`) on both sides. The rowstore baseline was forced
with `OPTION (IGNORE_NONCLUSTERED_COLUMNSTORE_INDEX)`, so both plans ran against the same table.

- **Reads: 43,248 → 12,914 pages (3.3× fewer).** The columnstore stores each column separately and
  compressed, so the query reads only the four columns it needs.
- **CPU: 15,348 → 2,806 ms (5.5× less). Elapsed: 8,354 → 1,851 ms (4.5× faster).**
  Batch mode processes ~590 rows per operator call (17,397 batches instead of 10.2M row-by-row calls).
- **Simpler plan.** Row mode needed a partial hash aggregate per thread, a repartition exchange,
  a sort and a stream aggregate. Batch mode does it in a single hash aggregate.
- **Where the cost moved.** In the columnstore plan the hash aggregate takes 81% of the cost: the
  scan became so cheap that the aggregation is the remaining bottleneck.
- **Measure cold vs. warm consistently.** A first warm-cache rowstore run took 3,870 ms. Comparing
  it with a cold-cache columnstore run would have understated the gain.

**When to use it:** large fact tables queried by scans and aggregations (reporting, `rpt` views).
**When not to:** point lookups and small, highly selective queries, where a rowstore B-tree seek
(case 1 and 2) is still the right tool.