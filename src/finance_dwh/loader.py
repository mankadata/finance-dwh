"""Load the Parquet source extracts into the SQL Server staging schema (stg).

Staging is a full refresh: each run truncates the stg tables and reloads every file.
Incremental logic (what is new or changed) lives in the stored procedures that move
data from stg to dwh. Every run is recorded in etl.load_batch / etl.load_log.
"""

from __future__ import annotations

import logging
import time
from collections.abc import Iterator
from dataclasses import dataclass
from pathlib import Path

import pyarrow.parquet as pq
import pyodbc

from finance_dwh.db import connect

log = logging.getLogger(__name__)

CHUNK_SIZE = 10_000
MONTHLY = "{}/year=*/month=*/*.parquet"  # one Parquet file per month


@dataclass(frozen=True)
class Dataset:
    name: str  # folder or file name under the source directory
    table: str  # target staging table
    pattern: str  # glob pattern of the Parquet files, relative to the source directory
    required: bool = True  # optional datasets are skipped when no file exists yet


DATASETS = [
    Dataset("chart_of_accounts", "stg.chart_of_accounts", "master/chart_of_accounts.parquet"),
    Dataset("customers", "stg.customers", "master/customers.parquet"),
    Dataset("vendors", "stg.vendors", "master/vendors.parquet"),
    Dataset("budget", "stg.budget", "master/budget.parquet"),
    Dataset("cost_centers", "stg.cost_centers", "cost_centers/snapshot=*/*.parquet"),
    Dataset("gl_journal_lines", "stg.gl_journal_lines", MONTHLY.format("gl_journal_lines")),
    Dataset("ar_invoices", "stg.ar_invoices", MONTHLY.format("ar_invoices")),
    Dataset("ar_receipts", "stg.ar_receipts", MONTHLY.format("ar_receipts")),
    Dataset("ap_invoices", "stg.ap_invoices", MONTHLY.format("ap_invoices")),
    Dataset("ap_payments", "stg.ap_payments", MONTHLY.format("ap_payments")),
    Dataset("fx_rates", "stg.fx_rates", "fx_rates/year=*/*.parquet", required=False),
]


def partition_values(path: Path) -> dict[str, str]:
    """Hive-style folder names as values: snapshot=2024-03/x.parquet -> {'snapshot': '2024-03'}."""
    return dict(part.split("=", 1) for part in path.parts if "=" in part)


def read_rows(path: Path, source_dir: Path, batch_id: int) -> tuple[list[str], list[tuple]]:
    """Read one Parquet file; return column names and row tuples with lineage columns added."""
    table = pq.read_table(path)
    data = [col.to_pylist() for col in table.columns]

    # cost center snapshots: the snapshot month comes from the folder name
    prefix_columns, prefix_values = [], []
    snapshot = partition_values(path).get("snapshot")
    if snapshot is not None:
        prefix_columns, prefix_values = ["snapshot_month"], [snapshot]

    # lineage: which run and which file every staging row came from
    lineage = [batch_id, path.relative_to(source_dir).as_posix()]

    columns = [*prefix_columns, *table.column_names, "load_batch_id", "source_file"]
    rows = [(*prefix_values, *values, *lineage) for values in zip(*data, strict=True)]
    return columns, rows


def iter_files(source_dir: Path, dataset: Dataset) -> Iterator[Path]:
    yield from sorted(source_dir.glob(dataset.pattern))


def insert_rows(cursor: pyodbc.Cursor, table: str, columns: list[str], rows: list[tuple]) -> None:
    placeholders = ", ".join("?" for _ in columns)
    sql = f"INSERT INTO {table} ({', '.join(columns)}) VALUES ({placeholders})"
    cursor.fast_executemany = True  # one round trip per chunk instead of one per row
    for start in range(0, len(rows), CHUNK_SIZE):
        cursor.executemany(sql, rows[start : start + CHUNK_SIZE])


def start_batch(conn: pyodbc.Connection) -> int:
    row = conn.execute(
        "INSERT INTO etl.load_batch (status) OUTPUT INSERTED.batch_id VALUES ('Running');"
    ).fetchone()
    conn.commit()
    return int(row[0])


def finish_batch(conn: pyodbc.Connection, batch_id: int, status: str, error: str | None = None):
    conn.execute(
        "UPDATE etl.load_batch SET status = ?, finished_at = SYSUTCDATETIME(), error_message = ? "
        "WHERE batch_id = ?;",
        status,
        error,
        batch_id,
    )
    conn.commit()


def load_dataset(conn: pyodbc.Connection, source_dir: Path, dataset: Dataset, batch_id: int) -> int:
    """Truncate the staging table and reload all files of one dataset. Returns the row count."""
    cursor = conn.cursor()
    log_id = cursor.execute(
        "INSERT INTO etl.load_log (batch_id, step_name, target_object) "
        "OUTPUT INSERTED.log_id VALUES (?, ?, ?);",
        batch_id,
        f"ingest {dataset.name}",
        dataset.table,
    ).fetchone()[0]
    conn.commit()
    try:
        files = list(iter_files(source_dir, dataset))
        if not files:
            raise FileNotFoundError(f"no files for {dataset.name} under {source_dir}")
        cursor.execute(f"TRUNCATE TABLE {dataset.table};")
        total = 0
        for path in files:
            columns, rows = read_rows(path, source_dir, batch_id)
            insert_rows(cursor, dataset.table, columns, rows)
            total += len(rows)
        cursor.execute(
            "UPDATE etl.load_log SET status = 'Succeeded', rows_affected = ?, "
            "finished_at = SYSUTCDATETIME() WHERE log_id = ?;",
            total,
            log_id,
        )
        conn.commit()
        return total
    except Exception as exc:
        conn.rollback()
        conn.execute(
            "UPDATE etl.load_log SET status = 'Failed', error_message = ?, "
            "finished_at = SYSUTCDATETIME() WHERE log_id = ?;",
            str(exc)[:4000],
            log_id,
        )
        conn.commit()
        raise


def load_staging(source_dir: Path) -> dict[str, int]:
    """Load every dataset into staging within one batch. Returns rows per staging table."""
    counts: dict[str, int] = {}
    with connect() as conn:
        batch_id = start_batch(conn)
        log.info("batch %s started", batch_id)
        try:
            for dataset in DATASETS:
                if not dataset.required and not list(iter_files(source_dir, dataset)):
                    log.warning("%s: no files yet, skipped", dataset.name)
                    continue
                started = time.perf_counter()
                counts[dataset.table] = load_dataset(conn, source_dir, dataset, batch_id)
                log.info(
                    "%-22s %8d rows  %5.1f s",
                    dataset.table,
                    counts[dataset.table],
                    time.perf_counter() - started,
                )
        except Exception as exc:
            finish_batch(conn, batch_id, "Failed", str(exc)[:4000])
            raise
        finish_batch(conn, batch_id, "Succeeded")
    return counts
