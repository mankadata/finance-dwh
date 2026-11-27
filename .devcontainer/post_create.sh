#!/usr/bin/env bash
# Runs once after the codespace container is created.
set -euo pipefail
cd "$(dirname "$0")/.."

# 1. Local secrets file (git-ignored)
[ -f .env ] || cp .env.example .env

# 2. SqlPackage - deploys .dacpac files
dotnet tool install -g microsoft.sqlpackage || dotnet tool update -g microsoft.sqlpackage

# 3. Microsoft ODBC driver 18 + sqlcmd - used by Python (pyodbc) and terminal queries
if ! grep -rqs "packages.microsoft.com/debian" /etc/apt/sources.list.d/; then
  curl -sSL -o /tmp/packages-microsoft-prod.deb https://packages.microsoft.com/config/debian/12/packages-microsoft-prod.deb
  sudo dpkg -i /tmp/packages-microsoft-prod.deb
  rm /tmp/packages-microsoft-prod.deb
fi
sudo apt-get update
sudo ACCEPT_EULA=Y apt-get install -y msodbcsql18 mssql-tools18 unixodbc-dev

# 4. Python packages (once requirements.txt exists - step 2)
if [ -f requirements.txt ]; then pip install -r requirements.txt; fi

echo "post_create done"