# 3 Ingestion: from files to staging

> **In plain words.** *Ingestion* means bringing data in. The source files are copied into
> "waiting room" tables in the database, called **staging**, exactly as they are, without
> any checks. Why not check them straight away? Because a check that fails while copying
> stops everything and leaves no trace. Once the data is inside the database, SQL can check
> every row, write down every problem, and decide what to do with it.

```bash
finance-dwh load        # Parquet files -> stg tables, one batch
```

## ETL or ELT?

| | ETL | ELT |
|---|---|---|
| Order | **E**xtract, **T**ransform, then **L**oad | **E**xtract, **L**oad, then **T**ransform |
| Where the logic runs | in a separate tool (SSIS, Informatica) | inside the database (T-SQL, Spark SQL) |
| Typical today | older on-premises platforms | cloud platforms, and most SQL Server warehouses |

This project is **ELT**: Python only moves the data, and every business rule runs in T-SQL.
The database is good at set-based work, and the rules stay in one place, versioned with the
rest of the database code.

## How the loader works

```mermaid
flowchart LR
    P["Parquet files<br/>one per month"] --> R["read with pyarrow<br/>+ lineage columns"]
    R --> T["TRUNCATE stg table"]
    T --> I["INSERT in chunks of 10,000<br/>fast_executemany"]
    I --> L["etl.load_log<br/>rows, time, status"]
```

| Technique | What it does | Why |
|---|---|---|
| **Full refresh** of staging (TRUNCATE + INSERT) | staging always holds the latest extract | simple and repeatable; "what is new" is decided later in SQL |
| **One transaction per table** | truncate and insert succeed or fail together | a failed load never leaves a half-empty table |
| **`fast_executemany`** in pyodbc | sends 10,000 rows in one network round trip | a few seconds instead of minutes for the 70,000 rows |
| **Lineage columns** `load_batch_id`, `source_file`, `loaded_at` | every row remembers which run and which file it came from | when a number looks wrong, you can trace it back to the file |
| **Partition values from folder names** | `snapshot=2024-03/` becomes the column `snapshot_month` | the Hive layout carries data that is not inside the file |
| **Batch and step log** `etl.load_batch`, `etl.load_log` | start, end, status, row count, error message per step | monitoring: what ran, how long, what failed |

### Why are staging tables so "loose"?

Every staging column is **nullable**, and the tables have no primary or foreign keys. That is
on purpose: a source file with a missing value or a duplicate must still arrive, so that the
data quality checks can see it and log it. Strict rules belong to the warehouse tables.

## Result

| Run | Result |
|---|---|
| `finance-dwh load` | 70,045 rows in 10 staging tables, one batch, every step `Succeeded` |

```sql
SELECT step_name, rows_affected, DATEDIFF(MILLISECOND, started_at, finished_at) AS ms, status
FROM etl.load_log
WHERE batch_id = (SELECT MAX(batch_id) FROM etl.load_batch);
```

## Most common load patterns

| Pattern | When to use it | Here |
|---|---|---|
| **Full load** | small tables, or when the source cannot say what changed | staging, dimensions |
| **Incremental load with a watermark** | large, growing tables with a "created at" or "modified at" column | general ledger fact (chapter 5) |
| **Upsert (MERGE)** | rows can be new or changed | dimensions (chapter 5) |
| **Change Data Capture (CDC)** | the source database logs every change | not used (the source is files) |
| **Snapshot** | the source sends the full state every month | cost centers (SCD2, chapter 4) |

## Bulk load options in the Microsoft world

| Option | Typical use |
|---|---|
| `pyodbc` with `fast_executemany` | Python scripts and services (used here) |
| `BULK INSERT`, `OPENROWSET(BULK ...)` | T-SQL reads a file directly from disk or Azure Blob Storage |
| `bcp` command line tool | very fast export and import of flat files |
| SSIS data flow | on-premises ETL packages |
| ADF **Copy activity** | cloud: files in Blob Storage into Azure SQL (chapter 10) |

## Learn more

- [pyodbc wiki: fast_executemany](https://github.com/mkleehammer/pyodbc/wiki/Features-beyond-the-DB-API) (GitHub)
- [Import and export of bulk data](https://learn.microsoft.com/sql/relational-databases/import-export/bulk-import-and-export-of-data-sql-server) (Microsoft Learn)
- *Fundamentals of Data Engineering* by Joe Reis and Matt Housley (O'Reilly, 2022): ingestion, ETL vs ELT, the data lifecycle
- [Copy activity in Azure Data Factory](https://learn.microsoft.com/azure/data-factory/copy-activity-overview) (Microsoft Learn)
