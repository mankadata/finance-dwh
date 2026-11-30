"""Database connection helper."""

import pyodbc

from finance_dwh.config import settings


def connect(autocommit: bool = False) -> pyodbc.Connection:
    """Open a connection to the configured SQL Server database."""
    return pyodbc.connect(settings.odbc_connection_string, autocommit=autocommit)