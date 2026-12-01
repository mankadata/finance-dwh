-- Monthly general ledger totals per account and cost center.
-- Cost center versions (SCD2) are reported by code, so history does not split the totals.
CREATE VIEW rpt.v_gl_monthly
AS
SELECT
    d.year_month,
    d.month_start,
    a.account_code,
    a.account_name,
    a.account_type,
    a.statement_type,
    cc.cost_center_code,
    cc.cost_center_name,
    SUM(f.debit_huf)  AS debit_huf,
    SUM(f.credit_huf) AS credit_huf,
    SUM(f.amount_huf) AS net_huf,
    COUNT_BIG(*)      AS line_count
FROM dwh.fct_gl_entries AS f
JOIN dwh.dim_date        AS d  ON d.date_key         = f.posting_date_key
JOIN dwh.dim_account     AS a  ON a.account_key      = f.account_key
JOIN dwh.dim_cost_center AS cc ON cc.cost_center_key = f.cost_center_key
GROUP BY d.year_month, d.month_start, a.account_code, a.account_name, a.account_type,
         a.statement_type, cc.cost_center_code, cc.cost_center_name;
