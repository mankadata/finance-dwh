-- Monthly profit and loss statement.
-- Revenue is shown positive (ledger credits), costs positive (ledger debits).
-- Window functions: year-to-date operating result and prior month revenue.
CREATE VIEW rpt.v_pnl_monthly
AS
WITH monthly AS (
    SELECT
        d.year_no,
        d.year_month,
        SUM(CASE WHEN a.account_type = 'Revenue'  THEN -f.amount_huf ELSE 0 END) AS revenue_huf,
        SUM(CASE WHEN a.account_code LIKE '8%'    THEN  f.amount_huf ELSE 0 END) AS cost_of_sales_huf,
        SUM(CASE WHEN a.account_code LIKE '5%'    THEN  f.amount_huf ELSE 0 END) AS operating_expenses_huf
    FROM dwh.fct_gl_entries AS f
    JOIN dwh.dim_date    AS d ON d.date_key    = f.posting_date_key
    JOIN dwh.dim_account AS a ON a.account_key = f.account_key
    WHERE a.statement_type = 'P&L'
    GROUP BY d.year_no, d.year_month
)
SELECT
    year_no,
    year_month,
    revenue_huf,
    cost_of_sales_huf,
    revenue_huf - cost_of_sales_huf AS gross_margin_huf,
    CAST(100.0 * (revenue_huf - cost_of_sales_huf) / NULLIF(revenue_huf, 0) AS DECIMAL(5, 1)) AS gross_margin_pct,
    operating_expenses_huf,
    revenue_huf - cost_of_sales_huf - operating_expenses_huf AS operating_result_huf,
    SUM(revenue_huf - cost_of_sales_huf - operating_expenses_huf)
        OVER (PARTITION BY year_no ORDER BY year_month ROWS UNBOUNDED PRECEDING) AS operating_result_ytd_huf,
    LAG(revenue_huf) OVER (ORDER BY year_month) AS revenue_prior_month_huf
FROM monthly;
