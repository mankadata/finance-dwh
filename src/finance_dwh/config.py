"""Central configuration, read from environment variables and the .env file."""

import os
from dataclasses import dataclass
from pathlib import Path

from dotenv import load_dotenv

REPO_ROOT = Path(__file__).resolve().parents[2]
load_dotenv(REPO_ROOT / ".env")


@dataclass(frozen=True)
class Settings:
    sql_server: str = os.getenv("SQL_SERVER", "localhost,1433")
    sql_database: str = os.getenv("SQL_DATABASE", "FinanceDWH")
    sql_user: str = os.getenv("SQL_USER", "sa")
    sql_password: str = os.getenv("MSSQL_SA_PASSWORD", "")
    data_dir: Path = REPO_ROOT / "data"

    @property
    def odbc_connection_string(self) -> str:
        return (
            "DRIVER={ODBC Driver 18 for SQL Server};"
            f"SERVER={self.sql_server};DATABASE={self.sql_database};"
            f"UID={self.sql_user};PWD={self.sql_password};"
            "Encrypt=yes;TrustServerCertificate=yes;"
        )


settings = Settings()