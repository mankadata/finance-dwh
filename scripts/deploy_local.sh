#!/usr/bin/env bash
# Build the SQL Database Project and publish it to the local DEV SQL Server.
# Usage (from the repo root): bash scripts/deploy_local.sh
set -euo pipefail

cd "$(dirname "$0")/.."          # always run from the repo root
set -a; source .env; set +a      # load MSSQL_SA_PASSWORD, SQL_SERVER, SQL_DATABASE

PROJECT=database/FinanceDWH/FinanceDWH.sqlproj
DACPAC=database/FinanceDWH/bin/Debug/FinanceDWH.dacpac

echo "==> Build"
dotnet build "$PROJECT"

echo "==> Publish to DEV ($SQL_DATABASE)"
sqlpackage /Action:Publish \
  /SourceFile:"$DACPAC" \
  /TargetServerName:localhost \
  /TargetDatabaseName:"$SQL_DATABASE" \
  /TargetUser:sa \
  /TargetPassword:"$MSSQL_SA_PASSWORD" \
  /TargetTrustServerCertificate:True \
  /p:AllowIncompatiblePlatform=True

echo "==> Done"