# 7 Performance tuning

> **In plain words.** A query that answers in 6 seconds on a test database can take minutes
> when the table grows, and a report that ten people open at 9 a.m. can slow down the whole
> server. *Tuning* means finding out **why** a query is slow, and changing the query or the
> indexes so that the database does less work. An **index** is like the index at the back of
> a book: instead of reading every page, you look up the word and jump to the right page.

All measurements below run on a **10.2 million row** copy of the general ledger
(`perf/00_setup_big_table.sql`, 200 × the generated data), on SQL Server 2025 in a 2-core
codespace. The scripts are in `perf/`, the full results in `perf/README.md`.

## How to measure: the method

Tuning without measuring is guessing. Every case follows the same steps:

| Step | How | Why |
|---|---|---|
| 1 Turn on the statistics | `SET STATISTICS IO, TIME ON;` | the **Messages** tab shows pages read and CPU / elapsed time |
| 2 **Turn on the actual execution plan** | VS Code (MSSQL): the **Enable Actual Plan** button; SSMS: `Ctrl+M` | shows *how* SQL Server ran the query, with real row counts |
| 3 Start from a cold cache | `CHECKPOINT; DBCC DROPCLEANBUFFERS;` | every run reads from disk, so runs are comparable (**DEV only**, never on production) |
| 4 Change **one** thing | one index, or one rewrite | otherwise you do not know what helped |
| 5 Measure again and compare | same query, same conditions | before / after numbers |

> **Lesson learned: turn on the actual plan *before* you run the query.** At first I ran the
> queries without it: the numbers appeared in Messages, but there was no plan to explain
> them. The *estimated* plan only shows what SQL Server *expects*; the **actual** plan also
> shows how many rows really came through each step, the warnings, and the execution mode
> (row or batch). Most tuning insights come from the gap between estimated and actual rows.

### Which number matters most?

| Number | Meaning | Comment |
|---|---|---|
| **logical reads** | 8 KB pages read from memory | the most stable measure of *work*; does not depend on server load |
| physical / read-ahead reads | pages read from disk | depends on what is already cached |
| **CPU time** | processor time, summed over all cores | higher than elapsed when the query runs in parallel |
| **elapsed time** | wall-clock time | what the user feels |

### Reading an execution plan

Read the plan **from right to left**: data flows from the tables on the right to the
`SELECT` on the left. The thicker the arrow, the more rows.

| Operator | Meaning | Good or bad? |
|---|---|---|
| **Index Seek** | jumps to the needed rows | usually good |
| **Index / Table Scan** | reads everything | fine for small tables or "all rows" queries; a warning sign for selective queries |
| **Key Lookup** | for each row found in an index, fetch missing columns from the table | fine for a few rows, expensive for thousands |
| **Hash Match** | join or aggregation using a hash table in memory | normal for big data sets |
| **Sort** | orders rows | expensive on many rows; may spill to disk |
| **Parallelism** | the work is split across cores | normal for big queries |
| **Compute Scalar** | calculates an expression | usually cheap |
| Yellow ⚠ warning | implicit conversion, spill, missing statistics | always read it |

## Case 1: covering index

**Question:** monthly totals of the Rent account (5210) in 2025.

| Step | Logical reads | CPU (ms) | Elapsed (ms) | Plan |
|---|---:|---:|---:|---|
| A no index | 90,839 | 2,016 | 6,004 | clustered index scan; "missing index" hint, impact 98% |
| B index on `(account_code, posting_date)` | 68,394 | 118 | 326 | seek + **21,800 key lookups** |
| C + `INCLUDE (amount_huf)` | **97** | **12** | **13** | index seek only |

**936× fewer reads, 460× faster.** Step B already found the rows quickly, but for each of the
21,800 rows SQL Server had to go back to the table to get `amount_huf`. With `INCLUDE`, the
index contains every column the query needs: it **covers** the query.

**Trade-off:** every index takes space and slows down inserts and updates. Covering indexes
are for frequent, important queries, not for every query.

## Case 2: SARGability and implicit conversion

A condition is **SARGable** (Search ARGument ABLE) when the index can be used to *search* for
it. Wrapping the column in a function, or comparing it with a different data type, breaks
that.

| Step | Query | Logical reads | CPU (ms) | Elapsed (ms) | Plan |
|---|---|---:|---:|---:|---|
| 2a | `WHERE YEAR(posting_date) = 2025 AND MONTH(posting_date) = 6` | | | 2,488 | index **scan**; 607K rows estimated, 432K actual |
| 2b | `WHERE posting_date >= '2025-06-01' AND posting_date < '2025-07-01'` | | | **152** | index **seek**, exact estimate |
| 2c | `document_no` (VARCHAR) compared with an **NVARCHAR** variable | 45,429 | 3,645 | 3,982 | scan + `CONVERT_IMPLICIT` ⚠ |
| 2d | the same with a **VARCHAR** variable | **19** | **1** | **10** | seek + 5 key lookups |

- **2a → 2b: 16× faster.** With `YEAR()` on the column, SQL Server must calculate the function
  for every row before it can compare. The date range leaves the column untouched, so the
  index can jump straight to June. The estimate also becomes exact, which leads to better
  plans in bigger queries.
- **2c → 2d: 2,400× fewer reads.** The column is `VARCHAR`, the variable `NVARCHAR`. SQL Server
  converts *every value of the column* to NVARCHAR to compare, so the index cannot seek. This
  happens often in real life: many applications and ORMs send every string as NVARCHAR.

| Not SARGable | SARGable rewrite |
|---|---|
| `WHERE YEAR(d) = 2025` | `WHERE d >= '2025-01-01' AND d < '2026-01-01'` |
| `WHERE CAST(dt AS DATE) = '2025-06-01'` | `WHERE dt >= '2025-06-01' AND dt < '2025-06-02'` (*) |
| `WHERE LEFT(code, 2) = 'CC'` | `WHERE code LIKE 'CC%'` |
| `WHERE ISNULL(x, 0) = 5` | `WHERE x = 5` |
| `WHERE amount * 1.27 > 1000` | `WHERE amount > 1000 / 1.27` |
| `WHERE varchar_col = N'abc'` | `WHERE varchar_col = 'abc'` (same data type) |

(*) `CAST(... AS DATE)` is a special case that SQL Server can still seek on, but the range
form is clear and always safe.

## Case 3: columnstore and batch mode

**Question:** monthly totals per account over the **whole** table (all 10.2M rows): a typical
reporting query.

| Step | Reads | CPU (ms) | Elapsed (ms) | Plan |
|---|---:|---:|---:|---|
| A rowstore index, **row mode** | 43,248 | 15,348 | 8,354 | index scan, partial aggregate → repartition → sort → stream aggregate |
| B nonclustered **columnstore**, **batch mode** | 12,914 (LOB) | 2,806 | 1,851 | columnstore scan (11 segments), single hash aggregate |

**3.3× fewer pages, 5.5× less CPU, 4.5× faster.** The rowstore baseline was forced with
`OPTION (IGNORE_NONCLUSTERED_COLUMNSTORE_INDEX)`, so both plans ran on the same table.

| Rowstore (normal index) | Columnstore |
|---|---|
| stores data **row by row**: all columns of a row together | stores data **column by column**, compressed |
| reads whole rows, even if you need 3 of 8 columns | reads only the columns the query needs |
| best for finding a few rows (seek) | best for scanning and aggregating millions of rows |
| **row mode**: each operator handles one row at a time | **batch mode**: up to about 900 rows per call (here 17,397 batches of ~590 rows) |

**Lesson learned: compare under the same conditions.** A first rowstore run with a warm cache
took 3,870 ms. Comparing it with a cold-cache columnstore run would have hidden half of the
gain.

**When to use columnstore:** large fact tables in a warehouse, queried by scans and
aggregations. **When not:** small tables, and queries that look up a few rows (cases 1 and 2).

## Tuning checklist: the most common fixes

| # | Check | Typical fix |
|---|---|---|
| 1 | Is the query reading far more rows than it returns? | an index on the filter columns |
| 2 | Many key lookups? | `INCLUDE` the missing columns (covering index) |
| 3 | Functions or calculations on columns in `WHERE` / `JOIN`? | rewrite as a SARGable condition |
| 4 | `CONVERT_IMPLICIT` warning? | use the column's data type in variables and parameters |
| 5 | Estimated rows very different from actual? | update statistics; simplify the condition |
| 6 | Big scans and aggregations on a fact table? | columnstore index |
| 7 | `SELECT *`? | select only the needed columns |
| 8 | Fast sometimes, slow other times with different parameters? | parameter sniffing: `OPTION (RECOMPILE)`, or Query Store plan forcing |
| 9 | Sort or hash warnings (spills to tempdb)? | better estimates, less data, an index in the right order |
| 10 | Row-by-row loops? | set-based rewrite |

## Learn more

- *SQL Server Execution Plans* (3rd ed.) by Grant Fritchey (Redgate, free e-book): how to read every operator
- *SQL Server 2022 Query Performance Tuning* (6th ed.) by Grant Fritchey (Apress, 2022)
- [Use The Index, Luke](https://use-the-index-luke.com/) by Markus Winand (free): indexing and SARGability explained simply
- Brent Ozar, [How to Think Like the SQL Server Engine](https://www.brentozar.com/training/think-like-sql-server-engine/) (free course)
- Niko Neugebauer, [Columnstore Indexes series](https://www.nikoport.com/columnstore/): over 100 articles on columnstore
- Microsoft Learn: [Query processing architecture guide](https://learn.microsoft.com/sql/relational-databases/query-processing-architecture-guide), [Index architecture and design guide](https://learn.microsoft.com/sql/relational-databases/sql-server-index-design-guide), [Columnstore indexes overview](https://learn.microsoft.com/sql/relational-databases/indexes/columnstore-indexes-overview), [Display an actual execution plan](https://learn.microsoft.com/sql/relational-databases/performance/display-an-actual-execution-plan)
