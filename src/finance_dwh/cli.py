"""Command line entry point: finance-dwh <command>."""

import argparse
import logging
from datetime import date
from pathlib import Path

from finance_dwh.config import settings


def cmd_ping(_args: argparse.Namespace) -> None:
    """Check that the database is reachable."""
    from finance_dwh.db import connect

    with connect() as conn:
        row = conn.execute(
            "SELECT DB_NAME(), CAST(SERVERPROPERTY('ProductVersion') AS nvarchar(128))"
        ).fetchone()
    print(f"Connected: database={row[0]} version={row[1]}")


def cmd_generate(args: argparse.Namespace) -> None:
    """Generate synthetic finance source data as Parquet files."""
    from finance_dwh.generator import generate

    year, month = (int(part) for part in args.start.split("-"))
    out = Path(args.out)
    manifest = generate(date(year, month, 1), args.months, out, args.scale, args.seed)
    print(f"Source data written to {out}")
    for name, rows in manifest["row_counts"].items():
        print(f"  {name:<20} {rows:>10,} rows")
    print("Injected data quality issues:")
    for name, count in manifest["data_quality_issues"].items():
        print(f"  {name:<28} {count:>6}")


def cmd_fx(args: argparse.Namespace) -> None:
    """Download daily EUR reference rates from the ECB and save them as Parquet."""
    from finance_dwh.fx import fetch_ecb_rates, write_fx_parquet

    rows = fetch_ecb_rates(date.fromisoformat(args.start), date.fromisoformat(args.end))
    counts = write_fx_parquet(rows, Path(args.out))
    for year, n in counts.items():
        print(f"  fx_rates {year}: {n:,} rates")


def cmd_load(args: argparse.Namespace) -> None:
    """Load the Parquet source extracts into the staging schema."""
    from finance_dwh.loader import load_staging

    counts = load_staging(Path(args.source))
    print(f"Loaded {sum(counts.values()):,} rows into {len(counts)} staging tables")


def main() -> None:
    logging.basicConfig(level=logging.INFO, format="%(asctime)s %(levelname)s %(message)s")
    parser = argparse.ArgumentParser(prog="finance-dwh")
    sub = parser.add_subparsers(dest="command", required=True)

    sub.add_parser("ping", help="Test the database connection").set_defaults(func=cmd_ping)

    gen = sub.add_parser("generate", help="Generate synthetic finance source data (Parquet)")
    gen.add_argument("--start", default="2024-01", help="first month, YYYY-MM (default 2024-01)")
    gen.add_argument("--months", type=int, default=24, help="number of months (default 24)")
    gen.add_argument("--scale", type=float, default=1.0, help="volume multiplier (default 1.0)")
    gen.add_argument("--seed", type=int, default=42, help="random seed (default 42)")
    gen.add_argument("--out", default=str(settings.data_dir / "source"), help="output folder")
    gen.set_defaults(func=cmd_generate)

    fx = sub.add_parser("fx", help="Download ECB EUR reference rates (Parquet)")
    fx.add_argument("--start", default="2024-01-01", help="first day, YYYY-MM-DD")
    fx.add_argument("--end", default="2025-12-31", help="last day, YYYY-MM-DD")
    fx.add_argument("--out", default=str(settings.data_dir / "source"), help="output folder")
    fx.set_defaults(func=cmd_fx)

    load = sub.add_parser("load", help="Load Parquet source extracts into staging (stg)")
    load.add_argument("--source", default=str(settings.data_dir / "source"), help="source folder")
    load.set_defaults(func=cmd_load)

    args = parser.parse_args()
    args.func(args)


if __name__ == "__main__":
    main()
