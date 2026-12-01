-- Step 4c: reporting layer
USE FinanceDWH;

-- 1. Account hierarchy (recursive CTE)
SELECT code_path, name_path FROM dwh.fn_account_hierarchy() ORDER BY code_path;

-- 2. P&L per month with year-to-date result and prior month revenue
SELECT * FROM rpt.v_pnl_monthly ORDER BY year_month;

-- 3. Budget vs actual: largest overspends in 2025
SELECT TOP (10) month_start, account_name, cost_center_code, actual_huf, budget_huf, variance_huf, variance_pct
FROM rpt.v_budget_vs_actual
WHERE month_start >= '2025-01-01'
ORDER BY variance_huf DESC;

-- 4. Accounts receivable aging at year end
SELECT aging_bucket, COUNT(*) AS invoices, SUM(open_amount_tc) AS open_amount
FROM rpt.fn_ar_aging('2025-12-31')
GROUP BY aging_bucket
ORDER BY aging_bucket;

-- 5. Trial balance report with subtotals (the TOTAL balance must be 0)
EXEC rpt.usp_trial_balance @period = '2025-06';

-- 6. Wrong parameter -> custom error message
EXEC rpt.usp_trial_balance @period = '2025/6';
