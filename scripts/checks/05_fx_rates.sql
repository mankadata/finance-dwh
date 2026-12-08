EXEC etl.usp_run_all;

-- Step 5: FX rates from the ECB API
USE FinanceDWH;

-- 1. Rates per currency: number of days, first and last day, range
SELECT currency, COUNT(*) AS days, MIN(rate_date) AS first_day, MAX(rate_date) AS last_day,
       MIN(rate_per_eur) AS min_rate, MAX(rate_per_eur) AS max_rate
FROM dwh.fx_rate
GROUP BY currency;

-- 2. "As of" lookup on a Sunday: uses the rate of the previous working day (Friday)
SELECT * FROM dwh.fn_fx_rate_huf('EUR', '2025-06-01');
SELECT * FROM dwh.fn_fx_rate_huf('USD', '2025-06-01');

-- 3. Month-end FX revaluation of open EUR invoices
SELECT TOP (10) * FROM rpt.fn_ar_fx_revaluation('2025-12-31') ORDER BY ABS(unrealized_fx_huf) DESC;

SELECT COUNT(*) AS open_invoices, SUM(open_huf_booked) AS booked_huf,
       SUM(open_huf_closing) AS closing_huf, SUM(unrealized_fx_huf) AS unrealized_fx_huf
FROM rpt.fn_ar_fx_revaluation('2025-12-31');

-- 4. Load log of the FX step
SELECT TOP (3) batch_id, step_name, rows_affected, status
FROM etl.load_log WHERE step_name = N'load fx_rate' ORDER BY log_id DESC;
