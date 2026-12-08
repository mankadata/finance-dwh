"""Tests for the ECB FX rate ingestion (no network needed)."""

from datetime import date
from decimal import Decimal

import pyarrow.parquet as pq

from finance_dwh.fx import fetch_ecb_rates, parse_ecb_csv, write_fx_parquet

SAMPLE = """KEY,FREQ,CURRENCY,CURRENCY_DENOM,EXR_TYPE,EXR_SUFFIX,TIME_PERIOD,OBS_VALUE
EXR.D.HUF.EUR.SP00.A,D,HUF,EUR,SP00,A,2024-12-30,411.35
EXR.D.HUF.EUR.SP00.A,D,HUF,EUR,SP00,A,2024-12-31,
EXR.D.HUF.EUR.SP00.A,D,HUF,EUR,SP00,A,2025-01-02,412.1
EXR.D.USD.EUR.SP00.A,D,USD,EUR,SP00,A,2025-01-02,1.0321
"""


class FakeResponse:
    text = SAMPLE

    def raise_for_status(self):
        pass


class FakeSession:
    def __init__(self):
        self.calls = []

    def get(self, url, params, timeout):
        self.calls.append((url, params))
        return FakeResponse()


def test_parse_skips_days_without_value():
    rows = parse_ecb_csv(SAMPLE)
    assert len(rows) == 3
    assert rows[0] == {
        "rate_date": date(2024, 12, 30),
        "currency": "HUF",
        "rate_per_eur": Decimal("411.3500"),
    }


def test_fetch_builds_the_ecb_query():
    session = FakeSession()
    fetch_ecb_rates(date(2024, 12, 30), date(2025, 1, 2), ("HUF", "USD"), session=session)
    url, params = session.calls[0]
    assert url.endswith("/EXR/D.HUF+USD.EUR.SP00.A")
    assert params == {"startPeriod": "2024-12-30", "endPeriod": "2025-01-02", "format": "csvdata"}


def test_write_one_file_per_year(tmp_path):
    counts = write_fx_parquet(parse_ecb_csv(SAMPLE), tmp_path)
    assert counts == {2024: 1, 2025: 2}
    table = pq.read_table(tmp_path / "fx_rates" / "year=2025" / "part.parquet")
    assert table.num_rows == 2
