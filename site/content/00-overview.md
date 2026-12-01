# Overview

> **In plain words.** A company records every sale, purchase and payment in its accounting
> system. Those records are good for daily work, but hard to report on: they are spread over
> many tables, they contain mistakes, and big questions make the system slow. A **data
> warehouse** is a separate database that collects these records every night, checks and
> cleans them, and organises them for questions like *"what did we spend on rent per month?"*
> or *"which customers pay late?"*. This site shows, step by step, how I built one, and
> **why** each step is done the way it is.

The project builds a **finance data warehouse** from zero on the Microsoft data stack. The
company is fictional: a mid-size Hungarian business with 24 months of bookkeeping data. The
tools and methods are the ones that data teams in banks, insurers and other large companies
use every day.

> **About this project.** This is a learning and knowledge-sharing project. I built it to
> practise the Microsoft data stack and to explain it in a way that anyone can follow. In my
> daily work I use partly different tools; the methods are the same. All data is fictional.

## How to read this site

Every chapter starts with an **"In plain words"** box for readers who do not work with
databases. After that come the technical details, the **most common and most useful
techniques** of the topic, and at the end a **"Learn more"** list with books, courses and
documentation. New words are explained in the [Glossary](#glossary).

## The journey of the data

```mermaid
flowchart LR
    A["1 Source system<br/>(accounting extracts)"] --> B["2 Staging<br/>copy as-is"]
    B --> C["3 Checks<br/>data quality"]
    C --> D["4 Warehouse<br/>star schema"]
    D --> E["5 Reports<br/>P&L, budget, aging"]
    C -. "bad journals" .-> Q["Quarantine"]
```

| Step | What happens | Chapter |
|---|---|---|
| 1 Source | Python generates realistic accounting extracts as Parquet files | [2 Source data](#source-data) |
| 2 Staging | Python copies the files into the database without changing them | [3 Ingestion](#ingestion) |
| 3 Checks | SQL rules look for unbalanced journals, unknown codes, duplicates | [6 Data quality](#data-quality) |
| 4 Warehouse | stored procedures load clean data into the star schema | [4 Data model](#data-model), [5 Stored procedures](#stored-procedures) |
| 5 Reports | views and functions answer business questions | [5 Stored procedures](#stored-procedures) |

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

Two things travel through the platform, and they travel separately:

- **Code** (the dotted line). Every table, view, function and stored procedure is a file in a
  database project. The project is packed into one `.dacpac` file and installed in each
  environment the same way.
- **Data**. In DEV the Python loader brings it in; in the cloud, Azure Data Factory does.
  After that, the **same** stored procedures process it in both places.

> **Why two environments?** DEV is a copy of SQL Server that runs inside my development
> machine; I can break it, rebuild it and test with 10 million rows. PROD is the "real"
> warehouse in the Azure cloud. Code only goes there through the automatic pipeline. This is
> how most companies work: never change production by hand.

## A typical enterprise setup

The job this project is aimed at describes a **hybrid** company: an older on-premises SQL
Server platform next to a newer Azure cloud platform. A typical picture:

```mermaid
flowchart LR
    subgraph SRC["Source systems"]
        ERP["ERP / finance"]
        HR["HR"]
        POL["Policy and claims"]
    end
    subgraph ONP["On-premises"]
        SSIS["SSIS packages"]
        SQLS["SQL Server DWH<br/>stored procedures"]
        AGENT["SQL Server Agent"]
        SSIS --> SQLS
        AGENT -.-> SSIS
    end
    subgraph CLOUD["Azure"]
        ADF2["Data Factory"]
        LAKE["Data lake / Fabric"]
        AZSQL["Azure SQL"]
        ADF2 --> LAKE --> AZSQL
    end
    BI["Power BI reports"]
    DEVOPS[["Azure DevOps<br/>Git, CI/CD"]]
    SRC --> SSIS
    SRC --> ADF2
    SQLS --> BI
    AZSQL --> BI
    DEVOPS -.-> SQLS
    DEVOPS -.-> AZSQL
```

The tools on the two sides do the same jobs under different names:

| Job | On-premises | Azure | In this project |
|---|---|---|---|
| Move data from sources | SSIS data flow | ADF Copy activity | Python loader (DEV), ADF (PROD) |
| Run T-SQL logic | SSIS Execute SQL Task | ADF Stored Procedure activity | `etl.usp_run_all` |
| Order of steps, retry | SSIS control flow | ADF pipeline | `etl.usp_run_all`, ADF pipeline |
| Scheduling | SQL Server Agent job | ADF trigger | Agent job (DEV), ADF trigger (PROD) |
| Connection details | connection manager | linked service | `.env`, linked service |

## Skills shown, and where

| Skill | Where |
|---|---|
| ETL / ELT: ingestion, transformation, orchestration | chapters 3 and 5 |
| Stored procedures, views, functions, object design | chapters 4 and 5 |
| Data quality | chapter 6 |
| Performance tuning | chapter 7 |
| Python automation and data processing | chapters 2 and 3 |
| Database as code, environments, Git | chapter 1 |

## Results so far

| What | Result |
|---|---|
| Source data | 70,045 rows in 10 data sets, 24 months |
| Data quality | every injected issue found; 41 broken journals (115 lines) quarantined |
| Ledger | 51,138 lines; debits minus credits = **0.00** |
| Re-run | loading everything a second time changes **0 rows** |
| Tuning | 936× fewer reads (covering index), 16× faster (SARGable filter), 4.5× faster (columnstore) |

## Status

| # | Chapter | Status |
|---|---|---|
| 1 | Setup: environment, tools, database project | done |
| 2 | Source data: Python generator | done |
| 3 | Ingestion: Parquet to staging | done |
| 4 | Data model: star schema | done |
| 5 | Stored procedures: loads, orchestration, reporting | done |
| 6 | Data quality | done |
| 7 | Performance tuning | done |
| 8 | FX rates from the ECB API | next |
| 9 | CI/CD with Azure DevOps | next |
| 10 | Azure Data Factory | next |
| 11 | SQL Server Agent job | next |
