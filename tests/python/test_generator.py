"""Tests for the synthetic finance data generator."""

import json
from datetime import date
from decimal import Decimal

import pyarrow.dataset as ds
import pytest

from finance_dwh.generator import generate


@pytest.fixture(scope="module")
def source(tmp_path_factory):
    out = tmp_path_factory.mktemp("source")
    manifest = generate(date(2024, 1, 1), months=3, out_dir=out, scale=0.2, seed=7)
    return out, manifest


def read(out, name):
    return ds.dataset(out / name, format="parquet", partitioning="hive").to_table().to_pylist()


def test_writes_one_partition_per_month(source):
    out, _ = source
    months = sorted(p.name for p in (out / "gl_journal_lines" / "year=2024").iterdir())
    assert months == ["month=01", "month=02", "month=03"]


def test_only_injected_journals_are_unbalanced(source):
    out, manifest = source
    totals: dict[str, Decimal] = {}
    for line in read(out, "gl_journal_lines"):
        totals[line["journal_id"]] = (
            totals.get(line["journal_id"], Decimal("0")) + line["debit_huf"] - line["credit_huf"]
        )
    unbalanced = {jid for jid, diff in totals.items() if diff != 0}
    assert unbalanced == set(manifest["data_quality_details"]["unbalanced_journals"])


def test_same_seed_gives_same_data(tmp_path):
    a = generate(date(2024, 1, 1), months=2, out_dir=tmp_path / "a", scale=0.1, seed=1)
    b = generate(date(2024, 1, 1), months=2, out_dir=tmp_path / "b", scale=0.1, seed=1)
    assert a["row_counts"] == b["row_counts"]
    assert a["data_quality_details"] == b["data_quality_details"]


def test_manifest_is_written(source):
    out, manifest = source
    on_disk = json.loads((out / "dq_manifest.json").read_text())
    assert on_disk["row_counts"] == manifest["row_counts"]