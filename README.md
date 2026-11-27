# Finance Data Warehouse on the Microsoft data stack

A portfolio project that builds an enterprise-style finance data platform end to end:
general ledger, accounts payable, accounts receivable and budget data are loaded into a
SQL Server data warehouse with T-SQL stored procedures, deployed through Azure DevOps
CI/CD to Azure SQL Database, orchestrated with Azure Data Factory, and published to a
Microsoft Fabric lakehouse for Power BI reporting.

> **Status:** step 1 - setup (in progress)

## Architecture

```mermaid
flowchart LR
    subgraph SRC["Sources"]
        GEN["Python generator<br/>finance data"]
        API["FX rate API<br/>ECB / MNB"]
    end

    subgraph DEV["DEV / TEST: SQL Server 2025 in the codespace"]
        LOAD["Python loader<br/>CSV, API to stg"]
        SQL["SQL Server 2025<br/>stored procedures"]
        TST["Tests, tuning<br/>tSQLt, 10-20M rows"]
        LOAD --> SQL --> TST
    end

    PIPE[["Azure DevOps pipeline<br/>build, TEST, deploy PROD"]]

    subgraph PROD["PROD: cloud (Azure + Fabric)"]
        ADF["Data Factory<br/>load, schedule"]
        AZ["Azure SQL Database<br/>production DWH"]
        LH["Fabric lakehouse<br/>Parquet / Delta"]
        PBI["Power BI<br/>reports"]
        ADF --> AZ --> LH --> PBI
    end

    GEN --> LOAD
    API --> LOAD
    GEN --> ADF
    API --> ADF
    SQL -. "code (dacpac)" .-> PIPE
    PIPE -. "code (dacpac)" .-> AZ
```

- The **pipeline carries code, not data**: tables, views and stored procedures are built
  into one `.dacpac` package and deployed to every environment.
- **Data arrives separately** in each environment: the Python loader in DEV,
  Azure Data Factory in PROD.
- The **same stored procedures** run in both databases.

## Environments

| Environment | Where | Purpose | Deployed by |
|---|---|---|---|
| **DEV** | SQL Server 2025 container in the codespace | development, large-volume performance tuning | `scripts/deploy_local.sh` |
| **TEST** | SQL Server 2025 container inside the Azure DevOps pipeline | automated build, deploy and tests on every push | pipeline |
| **PROD** | Azure SQL Database | production DWH, source for Data Factory and Fabric | pipeline, only after tests pass |

## Typical enterprise setup this project mirrors

Many finance and insurance companies run a legacy on-premises SQL Server data warehouse
(SSIS, T-SQL, SSRS) next to a new cloud data platform (Azure Data Factory, Fabric
lakehouse, Power BI), with Azure DevOps around both. This project rebuilds that picture
in miniature:

| Typical enterprise component | In this project |
|---|---|
| On-premises SQL Server DWH | SQL Server 2025 (DEV / TEST) |
| SSIS packages | T-SQL stored procedures + Azure Data Factory (concept mapping in `docs/`) |
| Cloud database | Azure SQL Database (PROD) |
| Azure Data Factory | Azure Data Factory |
| Fabric lakehouse, Parquet snapshots | Fabric lakehouse, Parquet / Delta snapshots |
| SSRS / Power BI | Power BI report + paginated report |
| Azure DevOps CI/CD | Azure DevOps Boards and Pipelines |

## Design decisions

- **SQL Server 2025** (Enterprise Developer edition) for DEV / TEST - the latest version,
  same compatibility level (170) as Azure SQL Database.
- **The SQL Database Project targets Azure SQL Database** - the build guarantees that
  every object also runs in PROD. On-premises-only features (SQL Server Agent jobs,
  filegroup partitioning) live in `onprem/` and run only on the local server.
- **Environment as code** - the codespace is defined in `.devcontainer/`; the database
  in `database/FinanceDWH/`. Both can be rebuilt from scratch in minutes.

### Database schemas

| Schema | Purpose | Medallion equivalent |
|---|---|---|
| `stg` | staging - source data loaded as-is | bronze |
| *(stored procedures)* | cleansing, validation, deduplication while loading `stg` to `dwh` | silver |
| `dwh` | dimensional model (`dim_` / `fct_` tables) | gold |
| `rpt` | reporting views and procedures | gold |
| `etl` | load framework: load log, watermarks, control tables | - |
| `dq` | data quality rules, results, quarantined rows | - |

The Fabric lakehouse uses explicit bronze / silver / gold layers.

## Domain

A fictional mid-size company with monthly closes over 2-3 years:

- **General ledger** - chart of accounts, journal lines, cost centers, fiscal periods, period close
- **Accounts payable** - vendor invoices, payments, open items
- **Accounts receivable** - customer invoices, receipts, aging
- **Budget** - monthly budget by cost center
- **FX rates** - EUR / HUF from a public REST API

The source data contains deliberate data quality issues (unbalanced journals, missing
cost centers, duplicate invoices, postings into closed periods, unmatched receipts).

## Repository layout

| Folder | Content |
|---|---|
| `.devcontainer/` | codespace definition (Python, .NET, Docker, sqlpackage, sqlcmd, Azure CLI) |
| `database/FinanceDWH/` | SQL Database Project - every database object as code |
| `scripts/` | local deploy and smoke test |
| `data_generator/` | Python source data generator and FX rate loader |
| `tests/` | tSQLt and pytest tests |
| `pipelines/` | Azure DevOps YAML pipelines |
| `adf/` | Azure Data Factory resources |
| `perf/` | performance tuning case studies (before / after) |
| `onprem/` | on-premises-only scripts (SQL Server Agent, filegroups) |
| `fabric/` | Microsoft Fabric items |
| `docs/` | design notes and decisions |

## Plan

| # | Step | Status |
|---|---|---|
| 1 | Setup - codespace, SQL Server 2025, SQL Database Project, Azure, Azure DevOps | in progress |
| 2 | Source data - Python generator, FX rate API | |
| 3 | Database objects - tables, keys, views, functions | |
| 4 | Stored procedures - load framework, SCD, facts, advanced patterns, reporting | |
| 5 | Tests - tSQLt, data quality checks | |
| 6 | CI/CD - Azure DevOps build, TEST, deploy to PROD | |
| 7 | Azure Data Factory pipelines | |
| 8 | Performance tuning case studies | |
| 9 | Microsoft Fabric lakehouse and Power BI | |
| 10 | Documentation | |

## Running it

1. Open the repository in a GitHub Codespace - the environment builds itself and
   SQL Server starts automatically.
2. Deploy the database: `bash scripts/deploy_local.sh`
3. Run `scripts/smoke_test.sql` in VS Code (mssql extension).

## License

All rights reserved. The code is published for portfolio review only.