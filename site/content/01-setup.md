# 1 Setup

The first chapter builds the working environment: a development machine in the cloud,
a local SQL Server, a database project and the Azure accounts for the cloud side.

## Three environments: DEV, TEST, PROD

| Environment | Where | Purpose | Deployed by |
|---|---|---|---|
| **DEV** | SQL Server 2025 container in a GitHub Codespace | development, large-volume performance tests | `scripts/deploy_local.sh` |
| **TEST** | SQL Server 2025 container inside the Azure DevOps pipeline | automated build, deploy and tests on every push | pipeline |
| **PROD** | Azure SQL Database | production warehouse, loaded by Data Factory | pipeline, only after tests pass |

> **Why three environments?** Changes should never go straight to production. DEV is
> where you experiment, TEST proves that the change deploys and behaves correctly on a
> clean database, PROD only receives code that has passed both. This is the standard
> promotion path in enterprise teams.

This also mirrors a typical hybrid enterprise: an on-premises SQL Server estate next to
a growing Azure platform. The same code runs on both.

## Environment as code: the dev container

Nothing is installed on the local computer. The development machine is a **GitHub
Codespace** described by three files in `.devcontainer/`:

| File | Role |
|---|---|
| `Dockerfile` | base image: Debian with Python 3.12 |
| `devcontainer.json` | add-ons (Docker, .NET 10, Azure CLI), VS Code extensions, start-up commands |
| `post_create.sh` | one-time installs: SqlPackage, ODBC driver 18, `sqlcmd`, the Python package |

Rebuilding the container recreates the whole toolchain in a few minutes, with the latest
patch versions.

> **Lesson learned.** The first rebuild failed: the base image contained a Yarn package
> repository whose signing key had expired, so `apt-get update` - and with it every
> add-on install - stopped. The fix is one line in the `Dockerfile` that removes the
> unused repository *before* the add-ons are installed.

## SQL Server 2025 in Docker

`docker-compose.yml` runs the official SQL Server 2025 Linux image in **Enterprise
Developer** edition - free for development and test, with every Enterprise feature
(partitioning, columnstore, compression) needed for performance tuning.

| Setting | Why |
|---|---|
| password from `.env` | no secrets in Git; `.env` is git-ignored |
| memory limit 3 GB | keeps the codespace responsive |
| named volume | data survives container restarts |
| health check (`SELECT 1`) | `docker compose up --wait` returns only when SQL Server really answers |

SQL Server 2025 uses database compatibility level **170** - the same as new Azure SQL
databases - so DEV and PROD understand exactly the same T-SQL.

## Database as code: the SQL Database Project

Every database object is a `.sql` file in `database/FinanceDWH/`. The project is built
into a **`.dacpac`** package, and **SqlPackage** deploys it:

1. it compares the package with the target database,
2. generates the script for the differences,
3. runs it.

This is **state-based deployment**: you describe *what* the database should look like,
the tool works out *how* to get there. Running the deploy twice changes nothing the
second time.

> **Why the project targets Azure SQL Database.** The build validates every object
> against the PROD platform, so nothing that works only on-premises can slip into
> production. SQL Server accepts almost everything Azure SQL does, so DEV and TEST
> deploy the same package with `AllowIncompatiblePlatform`. On-premises-only features
> (SQL Server Agent jobs, filegroup partitioning) live separately in `onprem/`.

### Schemas

| Schema | Purpose | Medallion equivalent |
|---|---|---|
| `stg` | staging - source data loaded as-is | bronze |
| *(stored procedures)* | cleansing, validation, deduplication on the way to `dwh` | silver |
| `dwh` | dimensional model: `dim_` and `fct_` tables | gold |
| `rpt` | reporting views and procedures | gold |
| `etl` | load framework: load log, watermarks, control tables | - |
| `dq` | data quality rules, results, quarantined rows | - |

> **stg / dwh / rpt or bronze / silver / gold?** Both describe the same idea - data gets
> cleaner and more business-ready layer by layer. The first is the classic SQL Server
> data warehouse vocabulary (Kimball), the second comes from lakehouse platforms. In a
> SQL Server warehouse the "silver" work usually happens *inside stored procedures*
> while loading, not in a separate table layer.

## Azure and Azure DevOps

- A personal **Azure subscription** with a monthly budget alert, so nothing can run up
  costs unnoticed. PROD uses the **Azure SQL Database free offer**.
- An **Azure DevOps** organization with Boards and Pipelines. Linking the subscription
  as the billing account unlocks the free Microsoft-hosted pipeline minutes
  (1,800 per month).
