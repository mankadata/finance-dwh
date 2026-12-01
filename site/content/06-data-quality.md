# 6 Data quality

> **In plain words.** Source data is never perfect. People type wrong codes, post invoices
> twice, or book a cost after the month was already closed. If the warehouse simply copies
> these mistakes, the reports will be wrong, and nobody will know why. So before the data
> enters the warehouse, a set of **rules** checks it. Every problem is written into a log.
> Serious problems are put aside in **quarantine** (like a "do not use" shelf), small ones
> are only reported.

## The rule catalogue

The rules are **data, not code**: they live in the table `dq.rules`, filled by the
post-deployment script. Changing a rule's severity does not need a code change.

| Rule | What it checks | Severity | Why it matters in finance |
|---|---|---|---|
| `GL_UNBALANCED` | debits ≠ credits in a journal | **Error** | the ledger no longer balances; every report is wrong |
| `GL_UNKNOWN_ACCOUNT` | account code not in the chart of accounts | **Error** | the amount cannot be placed in the P&L or the balance sheet |
| `AR_UNMATCHED_RECEIPT` | receipt for an invoice that does not exist | **Error** | cash cannot be matched; open items are wrong |
| `GL_UNKNOWN_COST_CENTER` | cost center code does not exist | Warning | the cost has no responsible manager (goes to "Unknown", -1) |
| `GL_CLOSED_COST_CENTER` | cost center was inactive on the posting date | Warning | the organisation changed, the source system did not |
| `GL_LATE_POSTING` | entered after the period was closed (5th of the next month) | Warning | an already reported month changes |
| `AP_DUPLICATE_INVOICE` | same vendor, invoice number and amount twice | Warning | risk of paying the same invoice twice |

## How the check works

```mermaid
flowchart LR
    S["new journal lines<br/>(after the watermark)"] --> R["7 rules<br/>set-based SQL"]
    R --> L["dq.issue_log<br/>every finding"]
    R -- "Error" --> Q["dq.quarantine_gl_journal_lines<br/>all lines of the journal"]
    Q -. "skipped by" .-> F["fact load"]
```

1. The procedure `dq.usp_check_gl_journal_lines` collects the new lines into a temp table.
2. Each rule is one `INSERT ... SELECT` into a table variable of issues.
3. All issues go to `dq.issue_log`, with the batch id, the business key and a readable detail
   (for example `debit - credit = 15000.00`).
4. Journals with an **Error** are copied, **with all their lines**, into quarantine. The fact
   load skips them. Why all lines? A journal is one business event; loading half of it would
   unbalance the ledger.

> **Error or warning: who decides?** In real projects, the business (here: the finance
> team) decides which problems must stop the data and which are only reported. The
> technical team builds the mechanism; that is why severity is a column, not code.

## Techniques used

| Technique | Rule |
|---|---|
| `GROUP BY ... HAVING SUM(debit) <> SUM(credit)` | unbalanced journals |
| `NOT EXISTS` against a dimension | unknown account, unknown cost center |
| Join to the **SCD2 version valid on the posting date** | closed cost center |
| Date arithmetic: `EOMONTH`, `DATEADD` | late posting |
| `ROW_NUMBER()` and `FIRST_VALUE()` `OVER (PARTITION BY ...)` | duplicate vendor invoices, and which document was first |

## Result: the checks found exactly what was injected

The generator writes a **manifest** of every problem it injected on purpose. Comparing the
issue log with the manifest proves that the rules work: nothing missed, nothing extra.

| Issue | Injected by the generator | Found by the checks |
|---|---:|---:|
| Unbalanced journals | 41 | 41 |
| Unknown cost center | 52 | 52 |
| Closed cost center | 16 | 16 |
| Late posting | 33 | 33 |
| Duplicate vendor invoice | 33 | 33 |
| Receipt without invoice | 22 | 22 |

Quarantine: **41 journals, 115 lines**. After loading, the ledger balances to **0.00**.

```sql
SELECT r.rule_code, r.severity, COUNT(*) AS issues
FROM dq.issue_log AS i
JOIN dq.rules AS r ON r.rule_code = i.rule_code
GROUP BY r.rule_code, r.severity
ORDER BY r.severity, r.rule_code;
```

## The six classic dimensions of data quality

| Dimension | Question | Example here |
|---|---|---|
| **Completeness** | is anything missing? | not a separate rule here; e.g. a P&L line without a cost center |
| **Validity** | does the value follow the rules? | unknown account code |
| **Uniqueness** | is anything there twice? | duplicate vendor invoice |
| **Consistency** | do related data agree? | debits = credits; receipt matches an invoice |
| **Timeliness** | did it arrive in time? | late posting after the close |
| **Accuracy** | does it match reality? | needs a trusted second source (reconciliation) |

## Learn more

- *DAMA-DMBOK: Data Management Body of Knowledge* (2nd ed., DAMA International, 2017): the reference for data quality and data governance
- *The Data Warehouse ETL Toolkit* by Ralph Kimball and Joe Caserta (Wiley, 2004): the chapter on cleaning and conforming (error event tables, audit dimensions)
- [Great Expectations](https://docs.greatexpectations.io/) and [dbt tests](https://docs.getdbt.com/docs/build/data-tests): popular data quality tools that follow the same idea of rules as configuration
