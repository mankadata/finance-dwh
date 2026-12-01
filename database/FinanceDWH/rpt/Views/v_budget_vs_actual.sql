-- Budget vs actual per month, P&L account and cost center.
-- Amounts follow the ledger sign convention (costs +, revenue -), variance = actual - budget.
-- FULL OUTER JOIN keeps lines that have only a budget or only actuals.
CREATE VIEW rpt.v_budget_vs_actual
AS
WITH actual AS (
    SELECT d.month_start, f.account_key, cc.cost_center_code, SUM(f.amount_huf) AS actual_huf
    FROM dwh.fct_gl_entries AS f
    JOIN dwh.dim_date        AS d  ON d.date_key         = f.posting_date_key
    JOIN dwh.dim_account     AS a  ON a.account_key      = f.account_key
    JOIN dwh.dim_cost_center AS cc ON cc.cost_center_key = f.cost_center_key
    WHERE a.statement_type = 'P&L'
    GROUP BY d.month_start, f.account_key, cc.cost_center_code
),
budget AS (
    SELECT d.month_start, b.account_key, cc.cost_center_code, SUM(b.amount_huf) AS budget_huf
    FROM dwh.fct_budget AS b
    JOIN dwh.dim_date        AS d  ON d.date_key         = b.month_key
    JOIN dwh.dim_cost_center AS cc ON cc.cost_center_key = b.cost_center_key
    GROUP BY d.month_start, b.account_key, cc.cost_center_code
)
SELECT
    COALESCE(x.month_start, b.month_start)           AS month_start,
    a.account_code,
    a.account_name,
    a.account_type,
    COALESCE(x.cost_center_code, b.cost_center_code) AS cost_center_code,
    ISNULL(x.actual_huf, 0)                          AS actual_huf,
    ISNULL(b.budget_huf, 0)                          AS budget_huf,
    ISNULL(x.actual_huf, 0) - ISNULL(b.budget_huf, 0) AS variance_huf,
    CAST(100.0 * (ISNULL(x.actual_huf, 0) - ISNULL(b.budget_huf, 0))
         / NULLIF(b.budget_huf, 0) AS DECIMAL(9, 1)) AS variance_pct
FROM actual AS x
FULL OUTER JOIN budget AS b
    ON  b.month_start      = x.month_start
    AND b.account_key      = x.account_key
    AND b.cost_center_code = x.cost_center_code
JOIN dwh.dim_account AS a ON a.account_key = COALESCE(x.account_key, b.account_key);
