# 2 Source data

> **In plain words.** Real company accounts are secret, so I wrote a Python program that
> *invents* them: customers, suppliers, invoices, payments and the bookkeeping entries behind
> them, for 24 months. The invented data follows real accounting rules, and it also contains
> some typical mistakes on purpose, so that the warehouse has something to catch.

The warehouse needs realistic source data. Real finance data is confidential, so a
Python generator simulates the monthly extracts of a mid-size Hungarian company's ERP
system.

## The Python package

The Python code is a proper installable package, not a folder of scripts:

| Part | Role |
|---|---|
| `pyproject.toml` | package metadata, dependencies, tool settings (pytest, ruff) |
| `src/finance_dwh/` | the code (`src` layout keeps tests honest - they import the installed package) |
| `config.py` | settings from environment variables / `.env` |
| `cli.py` | one command line tool: `finance-dwh <command>` |
| `tests/python/` | pytest tests |

```bash
finance-dwh generate --months 24 --scale 1 --seed 42
```

## What the generator produces

| Data set | Content | Rows (default) |
|---|---|---|
| Chart of accounts | 3-level hierarchy: class, group, account | 45 |
| Customers, vendors | master data, HUF and EUR partners | 120 / 60 |
| Cost centers | **monthly snapshots** - managers change, one cost center closes | 7 per month |
| General ledger journal lines | every business event as a balanced journal | ~51,000 |
| Customer invoices, receipts | accounts receivable | ~5,300 / ~4,800 |
| Vendor invoices, payments | accounts payable | ~3,400 / ~3,200 |
| Budget | monthly, per account and cost center | ~1,700 |

### Bookkeeping logic

Every business event creates a **balanced journal** (debits = credits), the core rule of
double-entry bookkeeping. For example, a domestic customer invoice of 100,000 HUF net:

| Account | Debit | Credit |
|---|---:|---:|
| 3110 Trade receivables | 127,000 | |
| 9110 Domestic sales | | 100,000 |
| 4670 Output VAT (27%) | | 27,000 |
| 8140 Cost of goods sold | 62,000 | |
| 2110 Goods for resale | | 62,000 |

The receipt later clears the receivable (debit bank, credit receivables). Payables,
payroll and depreciation follow the same pattern.

### Deliberate data quality issues

| Issue | Why it matters in finance |
|---|---|
| Unbalanced journals | the ledger no longer balances - reports are wrong |
| Unknown cost center (`CC999`) | costs cannot be allocated to a responsible manager |
| Posting to a closed cost center | the organisation changed, the source system did not |
| Posting into a closed period | already-reported months change after the close |
| Duplicate vendor invoice | risk of paying the same invoice twice |
| Receipt without an invoice | cash cannot be matched - open items are wrong |

Every injected issue is listed in `dq_manifest.json`, so tests can prove that the data
quality checks find **all** of them.

## Why Parquet and not CSV?

| | CSV | Parquet |
|---|---|---|
| Data types | everything is text; dates and numbers must be parsed | typed: dates, decimals, timestamps |
| Size | large | column-wise compression, much smaller |
| Reading | always the whole file | only the columns needed (column pruning) |
| Money amounts | risk of rounding / locale problems | exact `decimal(19,2)` |
| Typical use | legacy exports | data lakes, lakehouses, cloud data platforms |

Files are written **one per month**, in Hive-style folders
(`gl_journal_lines/year=2024/month=03/part.parquet`). Tools such as pandas, pyarrow,
Spark and Azure Data Factory understand this layout and can read single months only.

## Reproducibility and scale

- **Fixed seed** - the same seed always produces the same data (tested).
- **`--scale`** multiplies transaction volume: `--scale 10` produces ~500,000 ledger lines
  in about 9 seconds. The 10-20 million rows for performance tuning are multiplied later
  inside SQL Server, which is much faster than Python for that.

## Tests

| Test | What it proves |
|---|---|
| one partition per month | the folder layout is right |
| only injected journals are unbalanced | the bookkeeping logic is correct |
| same seed, same data | the generator is reproducible |
| manifest is written | data quality expectations are available to later tests |

## Most useful Python tools for data work

| Library | What it is for | Used here |
|---|---|---|
| **pandas** | tables in memory: filter, join, group, reshape | building the data sets |
| **pyarrow** | fast columnar data, reading and writing Parquet | Parquet files with exact decimals |
| **Faker** | realistic fake names, addresses, tax numbers | customers and vendors |
| **pytest** | automated tests | generator and loader tests |
| **ruff** | code style and error checks (linter) | the whole package |
| **argparse** | command line tools | `finance-dwh generate / load / ping` |

## Learn more

- *Python for Data Analysis* (3rd ed.) by Wes McKinney, the author of pandas, free online: [wesmckinney.com/book](https://wesmckinney.com/book/)
- [Apache Parquet documentation](https://parquet.apache.org/docs/) and the [pyarrow Parquet guide](https://arrow.apache.org/docs/python/parquet.html)
- [Python Packaging User Guide](https://packaging.python.org/) (why `pyproject.toml` and the `src` layout)
- [Faker documentation](https://faker.readthedocs.io/)
- Accounting basics in simple English: [AccountingCoach](https://www.accountingcoach.com/) (debits and credits, journals, the ledger)
