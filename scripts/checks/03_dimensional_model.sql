-- Step 3 checks: dimensional model and post-deployment reference data
USE FinanceDWH;

-- Calendar: expect 4,018 days, 2020-01-01 .. 2030-12-31
SELECT COUNT(*) AS days, MIN(full_date) AS first_day, MAX(full_date) AS last_day
FROM dwh.dim_date;

-- Unknown members: expect -1 (unknown) and -2 (not applicable)
SELECT cost_center_key, cost_center_code, cost_center_name
FROM dwh.dim_cost_center;

-- Data quality rules: expect 7
SELECT rule_code, severity, description
FROM dq.rules
ORDER BY severity, rule_code;