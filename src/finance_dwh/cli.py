"""Command line entry point: finance-dwh <command>."""

import argparse

from finance_dwh.db import connect


def cmd_ping(_args: argparse.Namespace) -> None:
    """Check that the database is reachable."""
    with connect() as conn:
        row = conn.execute(
            "SELECT DB_NAME(), CAST(SERVERPROPERTY('ProductVersion') AS nvarchar(128))"
        ).fetchone()
    print(f"Connected: database={row[0]} version={row[1]}")


def main() -> None:
    parser = argparse.ArgumentParser(prog="finance-dwh")
    sub = parser.add_subparsers(dest="command", required=True)
    sub.add_parser("ping", help="Test the database connection").set_defaults(func=cmd_ping)
    args = parser.parse_args()
    args.func(args)


if __name__ == "__main__":
    main()