# Overview

This project builds a **finance data warehouse** end to end on the Microsoft data stack:
a fictional mid-size company's general ledger, receivables, payables and budget flow from
source extracts into a SQL Server data warehouse, are transformed with T-SQL stored
procedures, deployed through Azure DevOps CI/CD to Azure SQL Database and loaded in the
cloud with Azure Data Factory.

The goal is to show, in working code, the skills a BI developer / data engineer uses
every day in an enterprise Microsoft environment - and to explain *why* each design
choice is made.

## Skills covered

| Skill | Where it is shown |
|---|---|
| **Expert T-SQL** - stored procedures, views, functions, object design | dimensional model, load framework, SCD2, data quality, reporting procedures |
| **Performance tuning** | case studies with before / after measurements on 10-20 million rows |
| **Data warehousing, dimensional modelling, ETL/ELT** | star schema, transaction and periodic snapshot facts, staging to DWH loads |
| **Azure Data Factory and Azure data services** | Parquet files in Blob Storage loaded into Azure SQL Database |
| **Azure DevOps, Git, CI/CD** | build, test and deploy pipeline: DEV, TEST, PROD |
| **Python for automation and data processing** | data generator, API ingestion, bulk loading, orchestration, reconciliation, tests |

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

Two flows run through the platform:

- **Code** travels along the dotted line. Every table, view, function and stored procedure
  lives in a SQL Database Project, is built into one `.dacpac` package and is deployed
  to each environment by the pipeline.
- **Data** arrives separately in each environment: the Python loader feeds DEV, Azure
  Data Factory feeds PROD. The same stored procedures then process it in both places.

## Why a finance company with generated data?

Real finance data is confidential, so the source data is **generated** - but it follows
real double-entry bookkeeping rules: every invoice, payment, payroll run and depreciation
creates a balanced journal entry. Because the generator is deterministic (fixed random
seed), anyone can rebuild exactly the same data set.

The data also contains **deliberate data quality issues** - unbalanced journals, unknown
or closed cost centers, postings into closed periods, duplicate vendor invoices,
receipts without an invoice - because detecting and handling them is a large part of the
real job.

## Chapters

| # | Chapter | Status |
|---|---|---|
| 1 | Setup - environments, tooling, database project | done |
| 2 | Source data - generator and FX rate ingestion | in progress |
| 3 | Database objects - tables, keys, views, functions | |
| 4 | Stored procedures - load framework, SCD, facts, reporting | |
| 5 | Tests and data quality | |
| 6 | CI/CD with Azure DevOps | |
| 7 | Azure Data Factory | |
| 8 | Performance tuning case studies | |
