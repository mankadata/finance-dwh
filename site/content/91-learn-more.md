# Learn more

Every chapter ends with its own sources. This page collects the best ones in one place, with a
suggested order for someone who wants to learn this field.

## Where to start

| Step | Topic | Resource |
|---|---|---|
| 1 | SQL and T-SQL basics | *T-SQL Fundamentals* (Itzik Ben-Gan), or the free [SQLServerCentral Stairways](https://www.sqlservercentral.com/stairways) |
| 2 | Data warehouse thinking | *The Data Warehouse Toolkit* (Kimball and Ross) |
| 3 | Python for data | *Python for Data Analysis* (Wes McKinney, free online) |
| 4 | How SQL Server works inside | Brent Ozar's free *How to Think Like the SQL Server Engine* |
| 5 | Performance tuning | *SQL Server Execution Plans* (Grant Fritchey, free e-book), *Use The Index, Luke* |
| 6 | The big picture of data engineering | *Fundamentals of Data Engineering* (Reis and Housley) |
| 7 | Azure data services | Microsoft Learn learning paths, see below |

## Books

| Book | Author(s) | Why read it |
|---|---|---|
| *T-SQL Fundamentals* (4th ed., 2023) | Itzik Ben-Gan | the clearest path to correct, set-based T-SQL |
| *T-SQL Window Functions* (2nd ed., 2019) | Itzik Ben-Gan | running totals, ranking, gaps and islands |
| *The Data Warehouse Toolkit* (3rd ed., 2013) | Ralph Kimball, Margy Ross | star schemas, facts, dimensions, SCD types; many industry examples incl. finance and insurance |
| *The Data Warehouse ETL Toolkit* (2004) | Ralph Kimball, Joe Caserta | ETL design, data quality, error handling |
| *SQL Server Execution Plans* (3rd ed.) | Grant Fritchey | every plan operator explained; free e-book from Redgate |
| *SQL Server 2022 Query Performance Tuning* (6th ed., 2022) | Grant Fritchey | indexes, statistics, parameter sniffing, Query Store |
| *Fundamentals of Data Engineering* (2022) | Joe Reis, Matt Housley | the data lifecycle: ingestion, storage, transformation, serving |
| *Python for Data Analysis* (3rd ed., 2022) | Wes McKinney | pandas from its author; free at [wesmckinney.com/book](https://wesmckinney.com/book/) |
| *Pro Git* (2nd ed.) | Scott Chacon, Ben Straub | Git from zero; free at [git-scm.com/book](https://git-scm.com/book) |
| *DAMA-DMBOK* (2nd ed., 2017) | DAMA International | data management and data quality reference |

## Free websites and courses

| Site | Good for |
|---|---|
| [Microsoft Learn: T-SQL reference](https://learn.microsoft.com/sql/t-sql/language-reference) | the official documentation of every statement and function |
| [Microsoft Learn: training](https://learn.microsoft.com/training/) | free learning paths for SQL Server, Azure SQL, Data Factory, Azure DevOps, Fabric |
| [Use The Index, Luke](https://use-the-index-luke.com/) | indexing for developers, very clearly explained |
| [Brent Ozar](https://www.brentozar.com/) | performance tuning blog; free course [How to Think Like the SQL Server Engine](https://www.brentozar.com/training/think-like-sql-server-engine/) |
| [SQLServerCentral Stairways](https://www.sqlservercentral.com/stairways) | step-by-step series: T-SQL, indexes, SSIS, data warehousing |
| [Simple Talk (Redgate)](https://www.red-gate.com/simple-talk/) | long articles on SQL Server, DevOps and databases |
| [Erland Sommarskog's articles](https://www.sommarskog.se/) | deep, practical articles: error handling, dynamic SQL, slow queries |
| [Niko Neugebauer: Columnstore series](https://www.nikoport.com/columnstore/) | everything about columnstore indexes |
| [Kimball Group techniques](https://www.kimballgroup.com/data-warehouse-business-intelligence-resources/kimball-techniques/dimensional-modeling-techniques/) | short definitions of every dimensional modelling technique |
| [AccountingCoach](https://www.accountingcoach.com/) | accounting basics in simple English: debits, credits, ledger, financial statements |
| [Azure DevOps Labs](https://www.azuredevopslabs.com/) | hands-on labs for Azure Pipelines |

## Official documentation used in this project

| Tool | Documentation |
|---|---|
| SQL Server on Linux in Docker | [Quickstart](https://learn.microsoft.com/sql/linux/quickstart-install-connect-docker) |
| SQL Database Projects, SqlPackage | [SQL database projects](https://learn.microsoft.com/sql/tools/sql-database-projects/sql-database-projects), [SqlPackage](https://learn.microsoft.com/sql/tools/sqlpackage/sqlpackage) |
| Query tuning | [Query processing architecture guide](https://learn.microsoft.com/sql/relational-databases/query-processing-architecture-guide), [Index design guide](https://learn.microsoft.com/sql/relational-databases/sql-server-index-design-guide) |
| Azure Data Factory | [Introduction](https://learn.microsoft.com/azure/data-factory/introduction) |
| Azure Pipelines | [Documentation](https://learn.microsoft.com/azure/devops/pipelines/) |
| Dev containers, Codespaces | [containers.dev](https://containers.dev/), [GitHub Codespaces](https://docs.github.com/codespaces) |
| Python | [pandas](https://pandas.pydata.org/docs/), [pyarrow](https://arrow.apache.org/docs/python/), [pyodbc wiki](https://github.com/mkleehammer/pyodbc/wiki), [pytest](https://docs.pytest.org/), [ruff](https://docs.astral.sh/ruff/) |
| Parquet | [parquet.apache.org](https://parquet.apache.org/docs/) |
| FX rates | [ECB Data Portal API](https://data.ecb.europa.eu/help/api/overview) |

## Certifications

Microsoft certifications change often (for example, the Azure Data Engineer exam DP-203 was
retired in 2025 and replaced by the Fabric Data Engineer exam DP-700), so always check the
current list on [Microsoft Learn: credentials](https://learn.microsoft.com/credentials/).
Relevant areas for this project: Azure database administration (Azure SQL, performance),
Fabric data engineering (pipelines, lakehouse), and Azure DevOps.
