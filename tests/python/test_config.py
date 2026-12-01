from finance_dwh.config import settings


def test_connection_string_uses_odbc_driver_18():
    assert "ODBC Driver 18 for SQL Server" in settings.odbc_connection_string