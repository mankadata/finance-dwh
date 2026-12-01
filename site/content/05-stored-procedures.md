# 5 Stored procedures, views and functions

> **In plain words.** A **stored procedure** is a saved program inside the database. Instead
> of sending a long SQL text every night, the scheduler simply says
> `EXEC etl.usp_run_all`, and the database runs the saved steps: load the dimensions, check
> the data, load the facts, write a log. A **view** is a saved query that looks like a table,
> and a **function** is a saved query that takes parameters, like *"the trial balance at
> 30 June"*.

## Why stored procedures?

| Benefit | Explanation |
|---|---|
| Logic close to the data | set-based SQL works on millions of rows without moving them over the network |
| One place for business rules | Python, ADF, SQL Agent and reports all call the same code |
| Security | users get `EXECUTE` permission on a procedure, not direct access to the tables |
| Reuse of plans | SQL Server compiles a procedure once and reuses the execution plan |
| Versioned and deployed with the database | every procedure is a file in the database project |

## The standard template

Every load procedure in the project follows the same skeleton. This is probably the
**single most useful pattern** in T-SQL development:

```sql
CREATE PROCEDURE dwh.usp_load_dim_account
    @batch_id INT
AS
BEGIN
    SET NOCOUNT ON;    -- no "n rows affected" messages: less network traffic
    SET XACT_ABORT ON; -- any runtime error rolls back the whole transaction

    DECLARE @log_id INT, @rows INT;
    EXEC etl.usp_log_start @batch_id, N'load dim_account', N'dwh.dim_account', @log_id OUTPUT;

    BEGIN TRY
        BEGIN TRANSACTION;
        -- ... the actual work, set-based ...
        COMMIT;
        EXEC etl.usp_log_end @log_id, 'Succeeded', @rows;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> 0 ROLLBACK;            -- undo the half-done work
        DECLARE @error NVARCHAR(4000) = ERROR_MESSAGE();
        EXEC etl.usp_log_end @log_id, 'Failed', NULL, @error;  -- write down what went wrong
        THROW;                                    -- and tell the caller
    END CATCH;
END;
```

| Element | Why it matters |
|---|---|
| `SET NOCOUNT ON` | standard first line of every procedure |
| `SET XACT_ABORT ON` | without it, some errors leave an open transaction behind |
| `BEGIN TRY ... BEGIN CATCH` | errors are handled instead of just stopping the script |
| `XACT_STATE()` | tells whether there is a transaction to roll back |
| `THROW` | re-raises the original error, so the scheduler sees the failure |
| log start / log end with `OUTPUT` parameter | every step leaves a row in `etl.load_log`: rows, duration, status, error |

## The load procedures

| Procedure | Pattern | What it shows |
|---|---|---|
| `usp_load_dim_account`, `_customer`, `_vendor` | **MERGE** (SCD type 1) | insert new rows, update changed ones in one statement |
| `usp_load_dim_cost_center` | **SCD type 2** | close the old version, insert the new one; change detection with a hash |
| `usp_load_fct_gl_entries` | **incremental load with a watermark** | only lines entered since the last run; surrogate key lookups; SCD2 "as of" join |
| `usp_load_fct_ar` | fact load with currency conversion | invoices and receipts, HUF amounts |
| `usp_load_fct_budget` | MERGE with aggregation | budget per month, account, cost center |
| `etl.usp_run_all` | **orchestrator** | runs everything in the right order inside one batch |

### MERGE: insert or update in one step

```sql
MERGE dwh.dim_account AS target
USING (SELECT ... FROM stg.chart_of_accounts) AS source
    ON target.account_code = source.account_code
WHEN MATCHED AND target.account_name IS DISTINCT FROM source.account_name
    THEN UPDATE SET account_name = source.account_name
WHEN NOT MATCHED BY TARGET
    THEN INSERT (account_code, account_name) VALUES (source.account_code, source.account_name)
OUTPUT $action INTO @changes;   -- 'INSERT' or 'UPDATE' for every touched row
```

- `IS DISTINCT FROM` (SQL Server 2022+) compares values **including NULLs** correctly.
  With `<>`, a change from NULL to a value would be missed.
- Updating only rows that really changed keeps the log small and the row count honest.
- `OUTPUT $action` counts what happened, for the load log.

### Incremental load with a watermark

```mermaid
flowchart LR
    W["etl.watermark<br/>last created_at loaded"] --> F["SELECT lines<br/>WHERE created_at > watermark"]
    F --> K["look up surrogate keys<br/>skip quarantined journals"]
    K --> I["INSERT into fct_gl_entries"]
    I --> N["move the watermark forward"]
```

The **watermark** is a bookmark: the latest `created_at` value already loaded. The next run
only reads lines after it, so the load time does not grow as history grows.

### Idempotency: safe to run again

A load is **idempotent** if running it twice gives the same result as running it once. Every
step here is idempotent:

| Step | How |
|---|---|
| dimensions | MERGE updates only real changes |
| SCD2 | only snapshot months newer than the last loaded version are processed |
| facts | watermark + `NOT EXISTS` on the business key (`journal_id`, `line_no`) |

**Result:** after a full load, running `EXEC etl.usp_run_all;` again writes `rows_affected = 0`
in every step. In practice this means: when a night fails, you fix the cause and simply run
it again.

### The orchestrator

```sql
EXEC etl.usp_run_all;   -- dimensions -> data quality -> facts, one batch, one log
```

The order matters: the data quality checks need the dimensions (to know which codes exist),
and the facts need the checks (to skip quarantined journals). If any step fails, the batch is
marked `Failed` with the error message, and the error is passed on to the caller
(SQL Server Agent or Data Factory), which can alert someone.

## Reporting: views, functions, procedures

| Object | Type | Technique |
|---|---|---|
| `rpt.v_gl_monthly` | view | joins and aggregation over the star schema |
| `rpt.v_pnl_monthly` | view | **window functions**: year-to-date total with `SUM() OVER`, prior month with `LAG()` |
| `rpt.v_budget_vs_actual` | view | **FULL OUTER JOIN**: keeps lines with only budget or only actuals |
| `dwh.fn_account_hierarchy` | inline table-valued function | **recursive CTE**: walks the account tree |
| `rpt.fn_trial_balance(@period_end)` | inline table-valued function | a "view with a parameter" |
| `rpt.fn_ar_aging(@as_of)` | inline table-valued function | **OUTER APPLY**, aging buckets (not due, 1-30, 31-60, 61-90, 90+ days overdue) |
| `rpt.usp_trial_balance @period` | procedure | input validation with `TRY_CAST` and `THROW`; **GROUPING SETS** for subtotals and a grand total |

### View, function or procedure?

| | View | Inline table-valued function | Stored procedure |
|---|---|---|---|
| Parameters | no | yes | yes |
| Use in `SELECT ... FROM`, `JOIN` | yes | yes | no |
| Several statements, temp tables, error handling | no | no (one SELECT) | yes |
| Changes data | no | no | yes |
| Best for | a reusable business definition | a parameterised view | a process, or a report with logic |

> **Inline vs multi-statement functions.** An inline table-valued function (`RETURNS TABLE
> AS RETURN SELECT ...`) is expanded into the calling query, so it is as fast as writing the
> SELECT by hand. Multi-statement functions and scalar functions are often much slower;
> SQL Server 2019+ can inline some scalar functions, but inline TVFs remain the safe choice.

## The T-SQL toolbox: most common and most useful

| Technique | Typical use | Used here |
|---|---|---|
| `JOIN`, `GROUP BY`, `HAVING` | every report | everywhere |
| CTE (`WITH ...`) | readable step-by-step queries | views, DQ checks |
| Window functions: `ROW_NUMBER`, `RANK`, `LAG`, `LEAD`, `SUM() OVER` | duplicates, running totals, previous period | P&L view, duplicate invoices |
| `MERGE` | upsert, SCD1 | dimensions, budget |
| `TRY ... CATCH`, `THROW`, transactions | reliable loads | every load procedure |
| Temp tables `#t` and table variables `@t` | intermediate results | SCD2, data quality |
| `CROSS APPLY`, `OUTER APPLY` | "for each row, run this subquery" | AR aging |
| Recursive CTE | hierarchies: accounts, org charts, bill of materials | account hierarchy |
| `GROUPING SETS`, `ROLLUP`, `CUBE` | subtotals and totals in one query | trial balance |
| `TRY_CAST`, `TRY_CONVERT` | safe type conversion of messy input | parameter checks |
| `EXISTS`, `NOT EXISTS` | "is there a matching row?" | idempotent fact load |
| `OUTPUT` clause | capture inserted / updated rows | MERGE logging |
| `HASHBYTES` | detect changes across many columns | SCD2 |
| Dynamic SQL with `sp_executesql` | object names or filters known only at runtime | not needed here |

### Common mistakes to avoid

| Mistake | Better |
|---|---|
| Row-by-row loops (cursors) over data | set-based statements; a cursor only for the *order* of work (here: snapshot months) |
| `SELECT *` in views and procedures | list the columns; the view does not break when the table changes |
| `NOLOCK` everywhere "for speed" | it can return missing or duplicate rows; use it only when you accept that |
| Functions on columns in `WHERE` | rewrite as a range (see chapter 7, SARGability) |
| Errors swallowed in `CATCH` | log them *and* `THROW` |
| Comparing with `<>` when NULLs are possible | `IS DISTINCT FROM`, or `ISNULL` on both sides |

## Results

| Check | Result |
|---|---|
| `fct_gl_entries` | 51,138 lines |
| Sum of debits minus credits | **0.00**: the ledger balances |
| Cost center history | CC200 new manager from 2024-12, CC400 from 2025-04, CC650 three versions |
| Second run of `etl.usp_run_all` | `rows_affected = 0` in every step |

## Learn more

- *T-SQL Fundamentals* (4th ed.) by Itzik Ben-Gan (Microsoft Press, 2023): the best start for solid T-SQL
- *T-SQL Window Functions* (2nd ed.) by Itzik Ben-Gan (Microsoft Press, 2019)
- [Transact-SQL reference](https://learn.microsoft.com/sql/t-sql/language-reference) (Microsoft Learn): [MERGE](https://learn.microsoft.com/sql/t-sql/statements/merge-transact-sql), [TRY...CATCH](https://learn.microsoft.com/sql/t-sql/language-elements/try-catch-transact-sql), [THROW](https://learn.microsoft.com/sql/t-sql/language-elements/throw-transact-sql), [GROUPING SETS](https://learn.microsoft.com/sql/t-sql/queries/select-group-by-transact-sql)
- Erland Sommarskog, [Error and Transaction Handling in SQL Server](https://www.sommarskog.se/error_handling/Part1.html): the classic article on TRY/CATCH and XACT_ABORT
- [SQLServerCentral Stairway series](https://www.sqlservercentral.com/stairways): free step-by-step courses (T-SQL, indexes, data warehousing)
