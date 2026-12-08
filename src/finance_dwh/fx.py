"""Daily EUR reference rates from the European Central Bank (ECB) Data Portal API.

The rates are saved as Parquet next to the other source extracts
(data/source/fx_rates/year=YYYY/part.parquet), so the staging loader picks them up
like any other source. Re-running for the same period overwrites the same files,
so the ingestion is idempotent.
"""

from __future__ import annotations

import csv
import io
import logging
from datetime import date
from decimal import Decimal
from pathlib import Path

import pyarrow as pa
import pyarrow.parquet as pq
import requests
from requests.adapters import HTTPAdapter
from urllib3.util.retry import Retry

log = logging.getLogger(__name__)

ECB_URL = "https://data-api.ecb.europa.eu/service/data/EXR/D.{currencies}.EUR.SP00.A"
SCHEMA = pa.schema(
    [
        ("rate_date", pa.date32()),
        ("currency", pa.string()),
        ("rate_per_eur", pa.decimal128(12, 4)),
    ]
)


def http_session() -> requests.Session:
    """Session that retries temporary failures (429, 5xx) with exponential backoff."""
    retry = Retry(
        total=5,
        backoff_factor=1,  # waits 1, 2, 4, 8 ... seconds
        status_forcelist=(429, 500, 502, 503, 504),
        allowed_methods=("GET",),
    )
    session = requests.Session()
    session.mount("https://", HTTPAdapter(max_retries=retry))
    return session


def parse_ecb_csv(text: str) -> list[dict]:
    """Turn the ECB csvdata response into rows; days without a value are skipped."""
    rows = []
    for record in csv.DictReader(io.StringIO(text)):
        value = record.get("OBS_VALUE", "").strip()
        if not value:
            continue
        rows.append(
            {
                "rate_date": date.fromisoformat(record["TIME_PERIOD"]),
                "currency": record["CURRENCY"],
                "rate_per_eur": Decimal(value).quantize(Decimal("0.0001")),
            }
        )
    return rows


def fetch_ecb_rates(
    start: date,
    end: date,
    currencies: tuple[str, ...] = ("HUF", "USD"),
    session: requests.Session | None = None,
) -> list[dict]:
    session = session or http_session()
    url = ECB_URL.format(currencies="+".join(currencies))
    params = {"startPeriod": start.isoformat(), "endPeriod": end.isoformat(), "format": "csvdata"}
    log.info("GET %s %s", url, params)
    response = session.get(url, params=params, timeout=30)
    response.raise_for_status()
    rows = parse_ecb_csv(response.text)
    if not rows:
        raise ValueError(f"ECB returned no rates for {start} - {end}")
    return rows


def write_fx_parquet(rows: list[dict], out_dir: Path) -> dict[int, int]:
    """One Parquet file per year: fx_rates/year=YYYY/part.parquet. Returns rows per year."""
    by_year: dict[int, list[dict]] = {}
    for row in rows:
        by_year.setdefault(row["rate_date"].year, []).append(row)
    for year, year_rows in by_year.items():
        path = out_dir / "fx_rates" / f"year={year}" / "part.parquet"
        path.parent.mkdir(parents=True, exist_ok=True)
        year_rows.sort(key=lambda r: (r["rate_date"], r["currency"]))
        pq.write_table(pa.Table.from_pylist(year_rows, schema=SCHEMA), path)
    return {year: len(year_rows) for year, year_rows in sorted(by_year.items())}
