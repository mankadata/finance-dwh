# Overview

> **About this project.** This is a learning and pet project. I built it to practise the
> Microsoft data stack, end to end, and to explain it so that anyone can follow.
>
> In my daily work I use partly different tools: **Oracle**, **Amazon Redshift** (cloud data
> warehouse on AWS), **dbt** (transformations in SQL), **Python** (ad hoc reports) and
> **Power BI** (reporting). The methods are the same; the tools differ.
>
> I took part in a **migration from Oracle to the AWS cloud**. There I built, and was
> responsible for, the **silver and gold layers**: cleaning the data, the business logic and
> the reporting model. I was not responsible for the whole process. That is exactly why I
> built this project: to practise the **full** procedure, from the source files to
> deployment, orchestration and tuning, in another technology environment.

The project builds a **finance data warehouse** from zero on the Microsoft data stack. The
company is fictional: a mid-size Hungarian business with 24 months of **finance data**:
general ledger, customer and supplier invoices, payments, budgets and exchange rates.
All data is fictional.

> **In plain words.** A company records every payment in its accounting system. Those
> records are good for daily work, but hard to report on: they are spread over many tables,
> they contain mistakes, and big questions make the system slow. A **data warehouse** is a
> separate database that collects these records every night, checks and cleans them, and
> organises them for questions like *"what did we spend on rent per month?"* or *"which
> customers pay late?"*. This site shows, step by step, how I built one, and **why** each
> step is done the way it is.

## How to read this site

Every chapter starts with an **"In plain words"** box for readers who do not work with
databases. After that come the technical details, the **most common and most useful
techniques** of the topic, and at the end a **"Learn more"** list with books, courses and
documentation. New words are explained in the [Glossary](#glossary).

## The journey of the data

```mermaid
flowchart LR
    A["① Sources<br/>finance systems"] --> B["② Staging<br/>copy as-is"]
    B --> C["③ Checks<br/>data quality"]
    C --> D["④ Warehouse<br/>star schema"]
    D --> E["⑤ Reports<br/>P&L, budget, aging"]
    C -. "bad journals" .-> Q["Quarantine"]
```

| Step | What happens | Where it runs | Read more |
|---|---|---|---|
| ① Sources | Python generates realistic finance extracts as Parquet files | files, outside the database | [Source data](#source-data) |
| ② Staging | the files are copied into the database without changes | `stg` schema | [Ingestion](#ingestion) |
| ③ Checks | SQL rules look for unbalanced journals, unknown codes, duplicates | `dq` schema | [Data quality](#data-quality) |
| ④ Warehouse | stored procedures load clean data into the star schema | `dwh` schema | [Data model](#data-model), [Stored procedures](#stored-procedures) |
| ⑤ Reports | views and functions answer business questions | `rpt` schema | [Stored procedures](#stored-procedures) |

> **Where do staging and the warehouse "live"?** In the **same database**, in different
> **schemas** (folders inside the database): `stg`, `dq`, `dwh`, `rpt`. The database itself
> runs in two places: on **SQL Server** (DEV, the on-premises style environment) and on
> **Azure SQL Database** (PROD, the cloud). So "staging" is not SQL Server, and "warehouse"
> is not Azure: both layers exist in both environments, with exactly the same code.

### Where finance data comes from in real life

In this project one Python program plays the role of all source systems. In a real company,
finance data typically comes from:

| Source system | Examples | Data |
|---|---|---|
| **ERP** (enterprise resource planning) | SAP S/4HANA, Oracle E-Business Suite, Oracle Fusion Cloud ERP, Microsoft Dynamics 365 Finance | general ledger, chart of accounts, cost centers, invoices |
| **Billing and invoicing** | own billing systems, Salesforce, Zuora | customer invoices, contracts |
| **Banks** | bank statements (for example camt.053 files), payment systems | receipts, payments, balances |
| **Payroll and HR** | Workday, SAP SuccessFactors, local payroll systems | salaries, employees, departments |
| **Budgeting and planning** | Excel, Anaplan, Oracle Hyperion / EPM, Workday Adaptive Planning | budgets, forecasts |
| **Industry systems** | insurance policy and claims systems, core banking systems | premiums, claims, loans, deposits |
| **Market data** | central banks (ECB, MNB), Bloomberg, Refinitiv | exchange rates, interest rates |

## Architecture

The numbers ① to ⑤ show the same steps as the journey above.

**Data flow**: the solid path that the data takes in each environment.

```mermaid
flowchart LR
    subgraph SRC["① Sources"]
        GEN["Python generator<br/>finance extracts (Parquet)"]
        API["FX rate API<br/>ECB"]
    end
    subgraph DEV["DEV: SQL Server 2025 (on-premises style)"]
        direction LR
        LOAD["Python loader"] --> STG["② Staging<br/>stg"] --> DQ["③ Data quality<br/>dq"] --> DWH["④ Warehouse<br/>dwh"] --> RPT["⑤ Reports<br/>rpt"]
        AGT["SQL Server Agent<br/>nightly job"] -. "starts ③ ④" .-> DQ
    end
    subgraph PROD["PROD: Azure (cloud)"]
        direction LR
        BLOB["Blob Storage<br/>Parquet files"] --> ADF["Data Factory"] --> ASTG["② Staging<br/>stg"] --> ADQ["③ Data quality<br/>dq"] --> ADWH["④ Warehouse<br/>dwh"] --> ARPT["⑤ Reports<br/>rpt"]
        ADF -. "starts ③ ④" .-> ADQ
    end
    GEN --> LOAD
    API --> LOAD
    GEN --> BLOB
```

**Code flow**: how the database code reaches each environment.

```mermaid
flowchart LR
    REPO[("Git repository<br/>database project")] -- "build + deploy script" --> DEVDB["DEV<br/>SQL Server 2025"]
    REPO -- "every commit" --> PIPE[["Azure DevOps pipeline<br/>build, test, deploy"]] -- "same dacpac" --> PRODDB["PROD<br/>Azure SQL Database"]
```

Two things travel through the platform, and they travel separately:

- **Data**. In DEV the Python loader brings it in; in the cloud, Azure Data
  Factory does. After that, the **same** stored procedures check it (③), load it (④) and
  serve it (⑤) in both places. The steps ③ and ④ are started by one orchestrator procedure,
  `etl.usp_run_all`: by SQL Server Agent in DEV and by Data Factory in PROD.
- **Code**. Every table, view, function and stored procedure is a file in a
  database project in Git. The project is packed into one `.dacpac` file and installed in
  each environment the same way: by a script in DEV, by the Azure DevOps pipeline in PROD.

> **Why two environments?** DEV is a copy of SQL Server that runs inside my development
> machine; I can break it, rebuild it and test with 10 million rows. PROD is the "real"
> warehouse in the Azure cloud. Code only goes there through the automatic pipeline. This is
> how most companies work: never change production by hand.

## A typical enterprise setup

Microsoft's **Azure Architecture Center** publishes reference architectures. The simplified
one below, for small and medium-sized businesses, shows the path that this project imitates:
an existing (legacy) data warehouse moves to Azure. A **data pipeline** copies the data into
**Azure SQL Database** (or SQL Managed Instance), where it is stored and processed.
**Microsoft Fabric** and **Power BI** then present it to the business.

![Simplified architecture of a modern data warehouse for small and medium-sized businesses](assets/img/ms-modern-dwh-smb.svg)

*Source: Microsoft, Azure Architecture Center,
[Modern data warehouses for small or medium-sized businesses](https://learn.microsoft.com/azure/architecture/example-scenario/data/small-medium-data-warehouse),
licensed under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/).*

| In the Microsoft diagram | In this project |
|---|---|
| Legacy data warehousing solution | DEV: SQL Server 2025 (on-premises style) with stored procedures and SQL Server Agent |
| Data pipeline | Azure Data Factory (PROD) |
| SQL Database or SQL Managed Instance: *store and process* | Azure SQL Database with the same stored procedures: `stg` → `dq` → `dwh` → `rpt` |
| Microsoft Fabric: *process and present* | `rpt` views and functions (Fabric is not used in this project) |
| Power BI | out of scope; the `rpt` layer is ready to be used by it |

The tools on the on-premises side and the cloud side do the same jobs under different names:

| Job | On-premises | Azure | In this project |
|---|---|---|---|
| Move data from sources | SSIS data flow | ADF Copy activity | Python loader (DEV), ADF (PROD) |
| Run T-SQL logic | SSIS Execute SQL Task | ADF Stored Procedure activity | `etl.usp_run_all` |
| Order of steps, retry | SSIS control flow | ADF pipeline | `etl.usp_run_all`, ADF pipeline |
| Scheduling | SQL Server Agent job | ADF trigger | Agent job (DEV), ADF trigger (PROD) |
| Connection details | connection manager | linked service | `.env`, linked service |

## Status

| Chapter | Skills shown | Status |
|---|---|---|
| [Setup](#setup) | environment as code, Docker, database project, Git | done |
| [Source data](#source-data) | Python data processing, Parquet | done |
| [Ingestion](#ingestion) | ETL / ELT, data ingestion, Python automation | done |
| [Data model](#data-model) | star schema, SCD type 2, database object design | done |
| [Stored procedures](#stored-procedures) | stored procedures, views, functions, orchestration | done |
| [Data quality](#data-quality) | rule-based checks, quarantine | done |
| [Performance](#performance) | execution plans, indexing, columnstore | done |
| FX rates | REST API ingestion (ECB) | next |
| CI/CD | Azure DevOps pipeline, deployment to Azure SQL | next |
| Azure Data Factory | cloud ingestion and orchestration | next |
| SQL Server Agent | on-premises scheduling | next |

## Results so far

| What | Result |
|---|---|
| Source data | 70,045 rows in 10 data sets, 24 months |
| Data quality | every injected issue found; 41 broken journals (115 lines) quarantined |
| Ledger | 51,138 lines; debits minus credits = **0.00** |
| Re-run | loading everything a second time changes **0 rows** |
| Tuning | 936× fewer reads (covering index), 16× faster (SARGable filter), 4.5× faster (columnstore) |
