# Finance Data Warehouse on the Microsoft data stack

An end-to-end **finance data warehouse** built the way enterprise Microsoft data teams
work: source extracts in Parquet, a SQL Server data warehouse with T-SQL stored
procedures, CI/CD through Azure DevOps, and an Azure cloud environment loaded by
Azure Data Factory.

**Build log with the design decisions explained:** https://mankadata.github.io/finance-dwh/

> **Status:** step 2 of 8 - source data (in progress)

## What this project demonstrates

| Skill | Where |
|---|---|
| **Expert T-SQL** - stored procedures, views, functions, database object design | `database/FinanceDWH/` |
| **Performance tuning** - before / after case studies on 10-20 million rows | `perf/` |
| **Data warehousing, dimensional modelling, ETL/ELT** - star schema, SCD2, snapshots | `database/FinanceDWH/` |
| **Azure Data Factory, Azure SQL Database, Blob Storage** | `adf/` |
| **Azure DevOps, Git, CI/CD** - build, test, deploy DEV to TEST to PROD | `pipelines/` |
| **Python automation and data processing** - generator, ingestion, orchestration, tests | `src/finance_dwh/`, `tests/` |

## The data: a fictional finance company

A mid-size Hungarian company (local currency HUF, partners in HUF and EUR) over 24 months:

- **General ledger** - chart of accounts, cost centers, balanced journals, monthly close
- **Accounts receivable / payable** - invoices, receipts, payments, aging
- **Budget and forecasts** - budget vs actual by account and cost center
- **FX rates** - EUR / HUF from the ECB API

All source data is **generated** with Python (`finance-dwh generate`), follows
double-entry bookkeeping rules and is reproducible from a seed. It contains
**deliberate data quality issues** - unbalanced journals, unknown or closed cost
centers, postings into closed periods, duplicate vendor invoices, unmatched receipts -
for the warehouse to detect.

## Architecture

```mermaid
flowchart LR
    subgraph SRC["Sources"]
        GEN["Python generator<br/>finance extracts (Parquet)"]
        API["FX rate API<br/>ECB"]
    end
    subgraph DEV["DEV / TEST: SQL Server 2025"]
        LOAD["Python loader<br/>Parquet to stg"]
        SQL["T-SQL<br/>stored procedures"]
        TST["Tests and tuning"]
        LOAD --> SQL --> TST
    end
    PIPE[["Azure DevOps pipeline<br/>build, test, deploy"]]
    subgraph PROD["PROD: Azure"]
        BLOB["Blob Storage<br/>Parquet"]
        ADF["Data Factory"]
        AZ["Azure SQL Database"]
        BLOB --> ADF --> AZ
    end
    GEN --> LOAD
    API --> LOAD
    GEN --> BLOB
    API --> ADF
    SQL -. "code (dacpac)" .-> PIPE
    PIPE -. "code (dacpac)" .-> AZ
```

- **Code** (tables, views, functions, procedures) is built into one `.dacpac` and deployed
  by the pipeline to every environment.
- **Data** arrives separately: the Python loader in DEV, Azure Data Factory in PROD.

| Environment | Where | Purpose |
|---|---|---|
| DEV | SQL Server 2025 container in a GitHub Codespace | development, large-volume tuning |
| TEST | SQL Server 2025 container in the Azure DevOps pipeline | automated build, deploy, tests |
| PROD | Azure SQL Database | production warehouse |

## Technology

| Area | Tools |
|---|---|
| Database | SQL Server 2025, Azure SQL Database, T-SQL, SQL Database Project (SDK-style), SqlPackage |
| Cloud | Azure Data Factory, Azure Blob Storage |
| DevOps | Git, GitHub, Azure DevOps Boards and Pipelines |
| Python | pandas, pyarrow (Parquet), Faker, pyodbc, requests, pytest, ruff |
| Environment | GitHub Codespaces, Docker, dev container (nothing installed locally) |

## Repository layout

| Folder | Content |
|---|---|
| `.devcontainer/` | development environment as code |
| `database/FinanceDWH/` | SQL Database Project - every database object as a file |
| `src/finance_dwh/` | Python package and `finance-dwh` command line tool |
| `tests/` | pytest and tSQLt tests |
| `scripts/` | local deploy, smoke test |
| `pipelines/` | Azure DevOps YAML pipelines |
| `adf/` | Azure Data Factory resources |
| `perf/` | performance tuning case studies |
| `onprem/` | SQL Server-only scripts (SQL Server Agent, filegroups) |
| `site/` | build log website (GitHub Pages) |

## Plan

| # | Step | Status |
|---|---|---|
| 1 | Setup - codespace, SQL Server 2025, database project, Azure, Azure DevOps | done |
| 2 | Source data - Python generator (Parquet), FX rate API | in progress |
| 3 | Database objects - tables, keys, constraints, indexes, views, functions | |
| 4 | Stored procedures - load framework, SCD, facts, data quality, reporting | |
| 5 | Tests - pytest, tSQLt, reconciliation | |
| 6 | CI/CD - Azure DevOps build, test, deploy | |
| 7 | Azure Data Factory - Parquet from Blob Storage to Azure SQL | |
| 8 | Performance tuning case studies | |

## Running it

1. Open the repository in a GitHub Codespace - the environment builds itself and
   SQL Server starts automatically.
2. Deploy the database: `bash scripts/deploy_local.sh`
3. Generate the source data: `finance-dwh generate`
4. Run the tests: `pytest`

## License

All rights reserved. The code is published for portfolio review only.
