# 1 Setup

> **In plain words.** Before building anything, you need a workshop. Here the workshop is a
> computer in the cloud (so nothing is installed on my laptop), a SQL Server database
> running on it, and a "project" that keeps every database object as a text file, so that
> the whole database can be rebuilt from code at any time.

## Two environments: DEV and PROD

| Environment | Where | Purpose | Deployed by |
|---|---|---|---|
| **DEV** | SQL Server 2025 container in a GitHub Codespace | development, tests with 10 million rows, SQL Server Agent | `scripts/deploy_local.sh` |
| **PROD** | Azure SQL Database (free offer) | the cloud warehouse, loaded by Data Factory | Azure DevOps pipeline |

> **Why separate environments?** You should never try out changes on the database that
> people use for real reports. DEV is the place to experiment and break things. PROD only
> receives code that was built and tested automatically. Large companies usually add a
> TEST (or UAT) environment in between; for a portfolio project two are enough to show the
> idea.

DEV also plays the role of the **on-premises** SQL Server, and PROD the role of the
**cloud**. The same code runs on both.

## Environment as code: the dev container

Nothing is installed on the local computer. The development machine is a **GitHub
Codespace**: a Linux computer in the cloud that VS Code connects to. It is described by
three files in `.devcontainer/`:

| File | Role |
|---|---|
| `Dockerfile` | base image: Debian Linux with Python 3.12 |
| `devcontainer.json` | add-ons (Docker, .NET 10, Azure CLI), VS Code extensions, start-up commands |
| `post_create.sh` | one-time installs: SqlPackage, ODBC driver 18, `sqlcmd`, the Python package |

Rebuilding the container recreates the whole toolchain in a few minutes.

> **Why "as code"?** If the environment is described in files, it is the same for everybody,
> it is versioned in Git, and "it works on my machine" problems disappear. The same idea is
> behind Docker, infrastructure as code (Bicep, Terraform) and database projects.

> **Lesson learned.** The first rebuild failed: the base image contained a Yarn package
> repository whose signing key had expired, so `apt-get update`, and with it every add-on
> install, stopped. The fix is one line in the `Dockerfile` that removes the unused
> repository *before* the add-ons are installed.

## SQL Server 2025 in Docker

`docker-compose.yml` runs the official SQL Server 2025 Linux image in **Developer**
edition: free for development and test, with every Enterprise feature (columnstore,
partitioning, compression, SQL Server Agent).

| Setting | Why |
|---|---|
| password from `.env` | no secrets in Git; `.env` is in `.gitignore` |
| memory limit 3 GB | keeps the codespace responsive |
| named volume | data survives container restarts |
| health check (`SELECT 1`) | `docker compose up --wait` returns only when SQL Server really answers |

SQL Server 2025 uses database compatibility level **170**, the same as new Azure SQL
databases, so DEV and PROD understand exactly the same T-SQL.

## Database as code: the SQL Database Project

Every database object is a `.sql` file in `database/FinanceDWH/`. The project is built
into one **`.dacpac`** package, and **SqlPackage** deploys it:

1. it compares the package with the target database,
2. generates a script for the differences,
3. runs it.

This is **state-based deployment**: you describe *what* the database should look like, and
the tool works out *how* to get there. Deploying twice changes nothing the second time.

| Approach | How it works | Typical tools |
|---|---|---|
| **State-based** | the desired end state is in code, the tool generates the change script | SQL Database Projects (dacpac), SSDT |
| **Migration-based** | you write numbered change scripts, the tool runs the new ones in order | Flyway, Liquibase, DbUp, EF migrations |

Both are common. Microsoft shops mostly use dacpac; migrations give more control over data
changes. A **post-deployment script** (`Scripts/Script.PostDeployment.sql`) runs after every
deploy and fills reference data: the calendar, the data quality rules, the unknown members.

> **Why the project targets Azure SQL Database.** The build checks every object against the
> cloud platform, so nothing that works only on-premises can slip into PROD. SQL Server
> accepts almost everything Azure SQL does, so DEV deploys the same package with
> `AllowIncompatiblePlatform`. SQL Server-only objects (the Agent job) live in `onprem/`.

### Schemas

A **schema** is a folder inside the database. It groups tables by purpose and makes
permissions easier.

| Schema | Purpose | Medallion equivalent |
|---|---|---|
| `stg` | staging: source data loaded as-is | bronze |
| *(stored procedures)* | cleansing, validation, type conversion on the way to `dwh` | silver |
| `dwh` | dimensional model: `dim_` and `fct_` tables | gold |
| `rpt` | reporting views, functions and procedures | gold |
| `etl` | load framework: batches, step log, watermarks | |
| `dq` | data quality rules, issues, quarantined rows | |

> **stg / dwh / rpt or bronze / silver / gold?** Both describe the same idea: data gets
> cleaner and more business-ready layer by layer. The first is the classic SQL Server
> warehouse vocabulary (Kimball), the second comes from lakehouse platforms (Databricks,
> Fabric). In a SQL Server warehouse the "silver" work usually happens *inside stored
> procedures* while loading, not in a separate layer of tables.

## Working with SQL in VS Code

The **MSSQL extension** turns VS Code into a SQL editor (similar to SQL Server Management
Studio, SSMS).

| Action | VS Code (MSSQL) | SSMS |
|---|---|---|
| Run the whole file or the selected lines | `Ctrl+Shift+E` | `F5` |
| Run the statement under the cursor | `Shift+Enter` | (select it, `F5`) |
| Include the actual execution plan | the **Enable Actual Plan** button | `Ctrl+M` |
| Show the estimated plan without running | **Estimated Plan** button | `Ctrl+L` |

> **Tip.** A statement with several parts (for example `CHECKPOINT; DBCC ...; SELECT ...`)
> must be selected as a whole, or `Shift+Enter` runs only one part.

## Azure and Azure DevOps

- A personal **Azure subscription** with a monthly budget alert, so nothing can run up costs
  unnoticed. PROD uses the **Azure SQL Database free offer**.
- An **Azure DevOps** organization with Pipelines. Linking the subscription as the billing
  account unlocks the free Microsoft-hosted pipeline minutes.

## Learn more

- [Dev containers specification](https://containers.dev/) and [GitHub Codespaces docs](https://docs.github.com/codespaces)
- [Run SQL Server Linux containers with Docker](https://learn.microsoft.com/sql/linux/quickstart-install-connect-docker) (Microsoft Learn)
- [SQL database projects](https://learn.microsoft.com/sql/tools/sql-database-projects/sql-database-projects) and [SqlPackage](https://learn.microsoft.com/sql/tools/sqlpackage/sqlpackage) (Microsoft Learn)
- [MSSQL extension for VS Code](https://learn.microsoft.com/sql/tools/visual-studio-code-extensions/mssql/mssql-extension-visual-studio-code) (Microsoft Learn)
- [Docker getting started](https://docs.docker.com/get-started/)
- *Pro Git* by Scott Chacon and Ben Straub, free online: [git-scm.com/book](https://git-scm.com/book)
