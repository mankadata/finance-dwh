# 4 Data model: the star schema

> **In plain words.** A warehouse stores two kinds of tables. **Fact tables** hold events and
> numbers: *"on 15 March, 127,000 HUF was posted to Trade receivables"*. **Dimension tables**
> describe the who, what, where and when: the account, the cost center, the customer, the
> date. Drawn on paper, the fact table sits in the middle and the dimensions around it, like
> the points of a star; that is why it is called a **star schema**. Reports then simply
> say: *"add up the numbers in the middle, grouped by something from the edge"*.

```mermaid
erDiagram
    dim_date ||--o{ fct_gl_entries : "posting date"
    dim_account ||--o{ fct_gl_entries : "account"
    dim_cost_center ||--o{ fct_gl_entries : "cost center"
    dim_date ||--o{ fct_budget : "month"
    dim_account ||--o{ fct_budget : "account"
    dim_cost_center ||--o{ fct_budget : "cost center"
    dim_customer ||--o{ fct_ar_invoice : "customer"
    dim_date ||--o{ fct_ar_invoice : "invoice and due date"
    fct_ar_invoice ||--o{ fct_ar_receipt : "paid by"
    dim_customer ||--o{ fct_ar_receipt : "customer"
```

## The tables

| Table | Type | One row is... |
|---|---|---|
| `dim_date` | dimension | one calendar day, 2020 to 2030 |
| `dim_account` | dimension | one general ledger account, with its 3-level hierarchy |
| `dim_cost_center` | dimension, **SCD type 2** | one *version* of a cost center |
| `dim_customer`, `dim_vendor` | dimension | one business partner |
| `fct_gl_entries` | transaction fact | one line of a journal entry |
| `fct_ar_invoice`, `fct_ar_receipt` | transaction fact | one customer invoice / one receipt |
| `fct_budget` | periodic fact | the budget of one account and cost center for one month |

> **The grain.** The first question for every fact table is: *what is one row?* This is
> called the **grain**. If the grain is clear, nobody adds up the wrong things.

## Surrogate keys and unknown members

Each dimension has its own number key (`account_key`, an `IDENTITY` column), next to the
code that the source system uses (`account_code`). This is a **surrogate key**.

| Why surrogate keys? | Example |
|---|---|
| history: one code can have several versions | cost center `CC650` has three rows with three keys |
| speed: a small integer is faster to join than a text code | `INT` (4 bytes) instead of `VARCHAR(20)` |
| independence from the source | a renamed code in the ERP does not break the warehouse |

Every dimension also has two special rows, created by the post-deployment script:

| Key | Meaning | Example |
|---|---|---|
| **-1** | Unknown: the source sent a code that does not exist | cost center `CC999` |
| **-2** | Not applicable: there is no value, and that is correct | balance sheet lines have no cost center |

This way **no fact row is ever lost** because of a missing or wrong code, and the totals in
reports always match the ledger. The problem is still visible: the amount sits on "Unknown".

## Slowly changing dimensions (SCD)

Dimension data changes over time: a cost center gets a new manager. What should happen to
the old reports?

| Type | What happens on a change | Use it when | Here |
|---|---|---|---|
| **SCD 0** | nothing, the original value stays | the value must never change (date of birth) | |
| **SCD 1** | the value is overwritten | history does not matter (fixing a typo, a new phone number) | accounts, customers, vendors |
| **SCD 2** | the old row is closed, a new version is added | history matters | **cost centers** |
| SCD 3 | a "previous value" column | only the last change matters | |

The SCD2 cost center table has extra columns:

| Column | Role |
|---|---|
| `valid_from`, `valid_to` | the dates when this version was true (open version: `9999-12-31`) |
| `is_current` | 1 for the latest version |
| `row_hash` | SHA2-256 hash of the tracked columns; a different hash means *something changed* |

Example from the generated data:

| cost_center_code | manager | valid_from | valid_to | is_current |
|---|---|---|---|---|
| CC200 | (old manager) | 2024-01-01 | 2024-11-30 | 0 |
| CC200 | (new manager) | 2024-12-01 | 9999-12-31 | 1 |

A cost posted in October 2024 is linked to the old version, a cost in January 2025 to the
new one. The **fact load picks the version that was valid on the posting date**:
`posting_date BETWEEN valid_from AND valid_to`.

## Constraints: letting the database guard the data

| Constraint / feature | Example in this project | What it prevents |
|---|---|---|
| `PRIMARY KEY` | `pk_dim_account (account_key)` | duplicate rows |
| `UNIQUE` | `uq_dim_account_code (account_code)` | two rows for the same account code |
| `FOREIGN KEY` | every fact key points to its dimension | facts pointing to nothing |
| `CHECK` | debit and credit are never both filled in | impossible bookkeeping lines |
| `CHECK` with tolerance | gross = net + VAT (±0.01) | wrong invoice totals |
| `DEFAULT` | `loaded_at DEFAULT SYSUTCDATETIME()` | missing load timestamps |
| **computed column**, `PERSISTED` | `amount_huf AS (debit_huf - credit_huf)` | the same formula written ten different ways |
| **filtered unique index** | only **one** current version per cost center (`WHERE is_current = 1`) | two "current" versions after a bug |

> **Why bother, when the procedures already load correct data?** Procedures have bugs, and
> people sometimes fix data by hand. A constraint is checked on *every* change, by the
> database itself. It is the last line of defence, and the optimizer can also use trusted
> constraints to build better plans.

## The calendar table

`dim_date` is filled once by the post-deployment script with **`GENERATE_SERIES`** (new in
SQL Server 2022): one row per day from 2020 to 2030, with year, quarter, month name,
`year_month`, ISO weekday, weekend flag, month start and month end. The key is a readable
integer, `yyyymmdd` (for example `20240315`).

Why a calendar table instead of date functions in every query? Reports often need things like
"month end", "fiscal year" or "working day", and they must be calculated **the same way
everywhere**.

## Naming conventions used

| Prefix | Meaning |
|---|---|
| `dim_`, `fct_` | dimension, fact table |
| `pk_`, `uq_`, `fk_`, `ck_`, `df_` | primary key, unique, foreign key, check, default constraint |
| `ix_`, `ux_` | index, unique index |
| `usp_`, `fn_`, `v_` | stored procedure, function, view |

Named constraints give readable error messages and stable names for deployments.

## Learn more

- *The Data Warehouse Toolkit* (3rd ed.) by Ralph Kimball and Margy Ross (Wiley, 2013): **the** book on star schemas, SCD types and grain
- [Kimball dimensional modeling techniques](https://www.kimballgroup.com/data-warehouse-business-intelligence-resources/kimball-techniques/dimensional-modeling-techniques/) (free summary of every technique)
- [Star schema guidance for Power BI](https://learn.microsoft.com/power-bi/guidance/star-schema) (Microsoft Learn): why star schemas also matter for reporting tools
- [Primary and foreign key constraints](https://learn.microsoft.com/sql/relational-databases/tables/primary-and-foreign-key-constraints) and [computed columns](https://learn.microsoft.com/sql/relational-databases/tables/specify-computed-columns-in-a-table) (Microsoft Learn)
- [GENERATE_SERIES](https://learn.microsoft.com/sql/t-sql/functions/generate-series-transact-sql) (Microsoft Learn)
