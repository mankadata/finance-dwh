# Finance Data Warehouse on the Microsoft data stack

A **finance data warehouse** built from zero, the way Microsoft data teams build them:
source extracts in Parquet, a SQL Server data warehouse with T-SQL stored procedures,
data quality checks, performance tuning on 10 million rows, and a cloud environment on Azure.

**Build log, written for non-specialists too:** https://mankadata.github.io/finance-dwh/

> **In plain words.** A company records every sale, purchase and payment in its accounting
> system. Those records are hard to report on directly. A *data warehouse* is a separate
> database that collects them, checks and cleans them, and organises them so that questions
> like *"what did we spend on rent per month?"* can be answered quickly and correctly.

## About this project

This is a **learning and pet project**. I built it to practise the Microsoft data stack end to
end, and to explain each step so that non-specialists can follow it too. All data is fictional.

In my daily work I use partly different tools: **Oracle**, **Amazon Redshift**, **dbt**,
**Python** (ad hoc reports) and **Power BI** (reporting). I took part in a migration from
Oracle to the AWS cloud, where I built and was responsible for the **silver and gold layers**
(cleansing, business logic, reporting model), not for the whole process. This project lets me
practise the **full** procedure, from source files to deployment, orchestration and tuning,
in another technology environment.

## Highlights

| What | Result |
|---|---|
| Source data | 24 months of finance data of a fictional Hungarian company (ledger, invoices, payments, budget), generated in Python, 70,045 rows in 10 Parquet data sets |
| Data quality | 7 rules. The checks found **exactly** the issues the generator injected; 41 broken journals (115 lines) were quarantined |
| General ledger | 51,138 lines loaded; debits minus credits = **0.00**, so the ledger balances |
| Re-runnable loads | running the whole load a second time changes **0 rows** |
| History (SCD type 2) | cost center manager changes kept as dated versions |
| Performance tuning | covering index: **936× fewer reads**; SARGable date filter: **16× faster**; columnstore: **4.5× faster** on 10.2M rows |

## What this project demonstrates

| Skill | Where in the code |
|---|---|
| **ETL / ELT: ingestion, transformation, orchestration** | `src/finance_dwh/loader.py` (Parquet to staging), `dwh/StoredProcedures/`, `etl/StoredProcedures/usp_run_all.sql` |
| **Stored procedures**: error handling, logging, transactions, MERGE, SCD1 / SCD2, incremental load | `database/FinanceDWH/dwh/StoredProcedures/`, `etl/` |
| **Views and functions**: window functions, recursive CTE, inline table-valued functions, GROUPING SETS | `database/FinanceDWH/rpt/`, `dwh/Functions/` |
| **Database object design**: star schema, keys, constraints, computed columns, filtered unique index | `database/FinanceDWH/dwh/Tables/` |
| **Data quality**: rule catalogue, issue log, quarantine | `database/FinanceDWH/dq/` |
| **Performance tuning**: execution plans, indexing, SARGability, columnstore | `perf/` |
| **Python automation and data processing**: CLI, Parquet, pyodbc bulk load, tests | `src/finance_dwh/`, `tests/python/` |
| **Database as code**: SQL Database Project, dacpac, state-based deployment | `database/FinanceDWH/`, `scripts/deploy_local.sh` |
| **Azure DevOps CI/CD, Azure Data Factory, SQL Server Agent** | `pipelines/`, `adf/`, `onprem/` (in progress) |

## Architecture

```mermaid
flowchart LR
    subgraph SRC["Sources"]
        GEN["Python generator<br/>ERP extracts (Parquet)"]
        API["FX rate API<br/>ECB"]
    end
    subgraph DEV["DEV: SQL Server 2025 (on-premises style)"]
        LOAD["Python loader<br/>Parquet to stg"]
        SP["T-SQL stored procedures<br/>stg to dwh, data quality"]
        RPT["rpt views and functions"]
        AGT["SQL Server Agent job"]
        LOAD --> SP --> RPT
        AGT -.-> SP
    end
    PIPE[["Azure DevOps pipeline<br/>build, test, deploy"]]
    subgraph PROD["PROD: Azure (cloud)"]
        BLOB["Blob Storage<br/>Parquet"]
        ADF["Data Factory"]
        AZ["Azure SQL Database<br/>same procedures"]
        BLOB --> ADF --> AZ
    end
    GEN --> LOAD
    API --> LOAD
    GEN --> BLOB
    SP -. "code (dacpac)" .-> PIPE
    PIPE -. "code (dacpac)" .-> AZ
```

Two separate flows:

- **Code** (every table, view, function and procedure) is one SQL Database Project. It is built
  into a single `.dacpac` package and deployed to each environment.
- **Data** arrives in each environment separately: the Python loader in DEV, Azure Data Factory
  in PROD. The same stored procedures process it in both places.

| Environment | Where | Purpose |
|---|---|---|
| DEV | SQL Server 2025 container in a GitHub Codespace | development, large-volume tuning, SQL Server Agent |
| PROD | Azure SQL Database (free offer) | cloud warehouse, deployed by the pipeline, loaded by Data Factory |

### A typical enterprise setup (what this project imitates)

Many finance and insurance companies have an on-premises data warehouse and move it to
Azure step by step. Microsoft's simplified reference architecture for this: a data pipeline
copies the data from the legacy warehouse into Azure SQL Database, where it is stored and
processed, and Microsoft Fabric and Power BI present it.

![Simplified architecture of a modern data warehouse for small and medium-sized businesses](site/assets/img/ms-modern-dwh-smb.svg)

*Source: Microsoft, Azure Architecture Center,
[Modern data warehouses for small or medium-sized businesses](https://learn.microsoft.com/azure/architecture/example-scenario/data/small-medium-data-warehouse),
licensed under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/).*

### How the tools map to each other

| Job | On-premises (SQL Server) | Cloud (Azure) | In this project |
|---|---|---|---|
| Move data from sources | SSIS data flow | ADF Copy activity | Python loader (DEV), ADF (PROD) |
| Run T-SQL logic | SSIS Execute SQL Task | ADF Stored Procedure activity | `etl.usp_run_all` |
| Control flow, order, retry | SSIS control flow | ADF pipeline | `etl.usp_run_all`, ADF pipeline |
| Scheduling | SQL Server Agent job | ADF trigger | Agent job (DEV), ADF trigger (PROD) |
| Connection details | SSIS connection manager | ADF linked service | `.env`, linked service |
| Deployment | SSIS catalog, dacpac | ARM / Bicep, dacpac | dacpac via Azure DevOps |

## Schemas and the medallion layers

| Schema | Content | Medallion equivalent |
|---|---|---|
| `stg` | source data loaded as-is, plus lineage columns | bronze |
| *(stored procedures)* | cleansing, validation, type conversion on the way to `dwh` | silver |
| `dwh` | star schema: `dim_` and `fct_` tables | gold |
| `rpt` | reporting views, functions, procedures | gold |
| `etl` | load framework: batches, step log, watermarks | |
| `dq` | data quality rules, issue log, quarantine | |

## Key design decisions

| Decision | Why |
|---|---|
| Parquet source files, partitioned by month | typed, compressed, readable by pandas, Spark and Data Factory alike |
| Staging tables are loose (all columns nullable, no keys) | the load never fails on bad data; the checks happen in SQL, where they are logged |
| Surrogate keys and unknown members (-1 unknown, -2 not applicable) | facts are never lost because of a missing or wrong code |
| SCD type 2 for cost centers | reports show the manager who was responsible *at the time* of the posting |
| Incremental load with a watermark | only new rows are processed; the load time does not grow with history |
| Every load step is re-runnable | a failed night can simply be restarted |
| Error rules quarantine, warning rules only log | wrong data never reaches reports, but small issues do not stop the business |
| The project targets Azure SQL Database | the build guarantees that the code also runs in the cloud |
| Development environment as code (dev container) | nothing installed locally; anyone can rebuild it in minutes |

## Technology

| Area | Tools |
|---|---|
| Database | SQL Server 2025, Azure SQL Database, T-SQL, SQL Database Project (SDK-style), SqlPackage |
| Python | pandas, pyarrow (Parquet), Faker, pyodbc, requests, pytest, ruff |
| Cloud and DevOps | Azure Data Factory, Blob Storage, Azure DevOps Pipelines, Git, GitHub Actions (site) |
| Environment | GitHub Codespaces, Docker, dev container, VS Code with the MSSQL extension |

## Repository layout

| Folder | Content |
|---|---|
| `.devcontainer/` | the development environment as code |
| `database/FinanceDWH/` | SQL Database Project: every database object is one file |
| `src/finance_dwh/` | Python package and the `finance-dwh` command line tool |
| `tests/python/` | pytest tests |
| `scripts/` | local deploy script and SQL check queries |
| `perf/` | performance tuning case studies with measurements |
| `pipelines/` | Azure DevOps pipeline (in progress) |
| `adf/` | Azure Data Factory resources (in progress) |
| `onprem/` | SQL Server-only objects: SQL Server Agent job (in progress) |
| `site/` | the build log website (GitHub Pages) |

## Status

| # | Step | Status |
|---|---|---|
| 1 | Setup: codespace, SQL Server 2025, database project | done |
| 2 | Source data: Python generator (Parquet) | done |
| 3 | Ingestion: Parquet to staging, load logging | done |
| 4 | Data model: star schema, SCD2, constraints | done |
| 5 | Stored procedures: loads, data quality, orchestration, reporting | done |
| 6 | Performance tuning case studies | done |
| 7 | FX rates from the ECB API | next |
| 8 | CI/CD with Azure DevOps, deploy to Azure SQL | next |
| 9 | Azure Data Factory: Blob Storage to Azure SQL | next |
| 10 | SQL Server Agent job for the nightly load | next |

## Running it

1. Open the repository in a GitHub Codespace. The environment builds itself and SQL Server starts.
2. Deploy the database: `bash scripts/deploy_local.sh`
3. Generate the source data: `finance-dwh generate`
4. Load it into staging: `finance-dwh load`
5. Run the warehouse load in SQL: `EXEC etl.usp_run_all;`
6. Run the tests: `pytest`

## License

All rights reserved. The code is published for portfolio review only.
