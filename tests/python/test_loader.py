"""Tests for the Parquet to staging loader (no database needed)."""

from datetime import date
from pathlib import Path

import pytest

from finance_dwh.generator import generate
from finance_dwh.loader import DATASETS, iter_files, partition_values, read_rows


@pytest.fixture(scope="module")
def source(tmp_path_factory) -> Path:
    out = tmp_path_factory.mktemp("source")
    generate(date(2024, 1, 1), months=2, out_dir=out, scale=0.1, seed=3)
    return out


def test_partition_values_from_folder_names():
    path = Path("gl_journal_lines/year=2024/month=03/part.parquet")
    assert partition_values(path) == {"year": "2024", "month": "03"}


def test_every_required_dataset_has_files(source):
    for dataset in (d for d in DATASETS if d.required):
        assert list(iter_files(source, dataset)), dataset.name


def test_rows_get_lineage_columns(source):
    path = next(iter_files(source, next(d for d in DATASETS if d.name == "gl_journal_lines")))
    columns, rows = read_rows(path, source, batch_id=99)
    assert columns[-2:] == ["load_batch_id", "source_file"]
    assert rows[0][-2:] == (99, "gl_journal_lines/year=2024/month=01/part.parquet")
    assert all(len(row) == len(columns) for row in rows)


def test_cost_center_snapshot_month_comes_from_folder(source):
    dataset = next(d for d in DATASETS if d.name == "cost_centers")
    columns, rows = read_rows(next(iter_files(source, dataset)), source, batch_id=1)
    assert columns[0] == "snapshot_month"
    assert rows[0][0] == "2024-01"