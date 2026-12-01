# Glossary

Short explanations of the words used on this site, in alphabetical order.

| Term | Meaning |
|---|---|
| **Azure Data Factory (ADF)** | Microsoft's cloud service for moving data and running data pipelines on a schedule |
| **Azure DevOps** | Microsoft's service for Git repositories, work items and CI/CD pipelines |
| **Azure SQL Database** | SQL Server as a cloud service: Microsoft runs the server, you use the database |
| **Batch mode** | SQL Server processes rows in groups (up to ~900) instead of one by one; much less CPU for big queries |
| **Bronze / silver / gold** | the "medallion" layers: raw data, cleaned data, business-ready data |
| **CI/CD** | Continuous Integration / Continuous Delivery: every code change is built, tested and deployed automatically |
| **Clustered index** | the order in which the table itself is stored; one per table |
| **Columnstore index** | stores data column by column, compressed; very fast for scanning and aggregating |
| **Computed column** | a column calculated from other columns; `PERSISTED` stores the result |
| **Constraint** | a rule the database enforces on every change: primary key, foreign key, unique, check, default |
| **Cost center** | a unit of the company (a department, a team) that costs are assigned to |
| **CTE** | Common Table Expression: a named subquery written with `WITH`, makes queries readable |
| **dacpac** | a package that describes every object of a database; SqlPackage deploys it |
| **Data warehouse (DWH)** | a database built for reporting and analysis, fed from operational systems |
| **Debit / credit** | the two sides of every bookkeeping entry; in each journal the totals must be equal |
| **Dev container** | a development environment described as code and running in a container |
| **Dimension** | a table that describes things: account, customer, date, cost center |
| **Docker / container** | a lightweight, isolated package of software that runs the same everywhere |
| **ELT / ETL** | Extract, Load, Transform / Extract, Transform, Load: the two orders of moving and reshaping data |
| **Execution plan** | the step-by-step recipe SQL Server chose to run a query; *estimated* (before) or *actual* (after, with real row counts) |
| **Fact** | a table of events and measures: journal lines, invoices, budget amounts |
| **General ledger (GL)** | the main accounting record of a company: every journal entry on every account |
| **Grain** | what one row of a fact table means |
| **Idempotent** | running something twice gives the same result as running it once |
| **Incremental load** | loading only new or changed rows, not everything again |
| **Index seek / scan** | jumping directly to the needed rows / reading all rows |
| **Ingestion** | bringing data from sources into the data platform |
| **Journal (entry)** | one business event in bookkeeping, made of two or more lines (debits and credits) |
| **Key lookup** | fetching extra columns from the table for a row found in a nonclustered index |
| **Lineage** | information about where a row came from (which file, which load) |
| **Logical reads** | number of 8 KB pages SQL Server read from memory to answer a query |
| **MERGE** | one T-SQL statement that inserts, updates (and can delete) rows by comparing two tables |
| **On-premises** | running on the company's own servers, not in the cloud |
| **Orchestration** | running the steps of a data process in the right order, with error handling |
| **Parquet** | a compressed, typed, column-oriented file format used by data platforms |
| **Post-deployment script** | SQL that runs after every deploy, for example to fill reference data |
| **Quarantine** | a table where rows that failed a serious check are kept, out of the reports |
| **SARGable** | a condition written so that an index can be used to search for it |
| **Schema** | a named group of objects inside a database (`stg`, `dwh`, `rpt`) |
| **SCD (slowly changing dimension)** | the method of handling changes in dimension data; type 1 overwrites, type 2 keeps history |
| **SQL Server Agent** | the scheduler built into SQL Server; runs jobs at set times |
| **SSIS** | SQL Server Integration Services: Microsoft's on-premises ETL tool |
| **Staging** | tables where source data first lands, unchanged |
| **Star schema** | a fact table in the middle, linked to dimension tables around it |
| **State-based deployment** | describe the desired database; a tool generates the change script |
| **Stored procedure** | a saved T-SQL program inside the database |
| **Surrogate key** | an integer key created by the warehouse, independent of the source system's code |
| **T-SQL** | Transact-SQL: Microsoft's version of the SQL language |
| **Table-valued function (inline)** | a saved query with parameters that can be used like a table |
| **Trial balance** | a list of every account with its debit and credit totals; the totals must match |
| **Unknown member** | a special dimension row (-1, -2) used when a code is missing or wrong |
| **View** | a saved query that can be used like a table |
| **Watermark** | a bookmark that records how far the last incremental load got |
| **Window function** | a calculation over a group of rows that keeps every row: running totals, ranking, previous value |
