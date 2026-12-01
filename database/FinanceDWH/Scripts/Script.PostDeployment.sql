/*
Post-deployment script - runs after every deployment, so every statement is re-runnable.
Fills reference data that the code depends on:
  1. dq.rules             data quality rule catalogue
  2. dwh.dim_date         calendar 2020-2030
  3. unknown members      key -1 (unknown code) and -2 (not applicable) in every dimension
*/

-- 1. Data quality rules ------------------------------------------------------
MERGE dq.rules AS target
USING (VALUES
    ('GL_UNBALANCED',          N'Journal debits and credits do not match',                  'Error'),
    ('GL_UNKNOWN_ACCOUNT',     N'Account code not in the chart of accounts',                'Error'),
    ('GL_UNKNOWN_COST_CENTER', N'Cost center code does not exist',                          'Warning'),
    ('GL_CLOSED_COST_CENTER',  N'Posting to an inactive cost center',                       'Warning'),
    ('GL_LATE_POSTING',        N'Entered after the period was closed (5th of next month)',  'Warning'),
    ('AP_DUPLICATE_INVOICE',   N'Same vendor invoice number and amount entered twice',      'Warning'),
    ('AR_UNMATCHED_RECEIPT',   N'Receipt refers to an invoice that does not exist',         'Error')
) AS source (rule_code, description, severity)
    ON target.rule_code = source.rule_code
WHEN MATCHED THEN
    UPDATE SET description = source.description, severity = source.severity
WHEN NOT MATCHED BY TARGET THEN
    INSERT (rule_code, description, severity) VALUES (source.rule_code, source.description, source.severity);

-- 2. Calendar ----------------------------------------------------------------
IF NOT EXISTS (SELECT 1 FROM dwh.dim_date)
BEGIN
    INSERT INTO dwh.dim_date
        (date_key, full_date, year_no, quarter_no, month_no, month_name, year_month,
         day_of_month, iso_weekday, is_weekend, month_start, month_end)
    SELECT
        CONVERT(INT, CONVERT(CHAR(8), d.full_date, 112)),
        d.full_date,
        YEAR(d.full_date),
        DATEPART(QUARTER, d.full_date),
        MONTH(d.full_date),
        DATENAME(MONTH, d.full_date),
        CONVERT(CHAR(7), d.full_date, 126),
        DAY(d.full_date),
        (DATEPART(WEEKDAY, d.full_date) + @@DATEFIRST - 2) % 7 + 1,  -- ISO: Monday = 1, independent of DATEFIRST
        CASE WHEN (DATEPART(WEEKDAY, d.full_date) + @@DATEFIRST - 2) % 7 + 1 >= 6 THEN 1 ELSE 0 END,
        DATEFROMPARTS(YEAR(d.full_date), MONTH(d.full_date), 1),
        EOMONTH(d.full_date)
    FROM (
        SELECT DATEADD(DAY, s.value, CAST('2020-01-01' AS DATE)) AS full_date
        FROM GENERATE_SERIES(0, DATEDIFF(DAY, '2020-01-01', '2030-12-31')) AS s
    ) AS d;
END;

-- 3. Unknown members ---------------------------------------------------------
-- -1 = the source code is unknown (data quality issue)
-- -2 = not applicable (e.g. balance sheet lines have no cost center)
SET IDENTITY_INSERT dwh.dim_account ON;
INSERT INTO dwh.dim_account (account_key, account_code, account_name, account_type, account_level, is_posting)
SELECT v.account_key, v.account_code, v.account_name, 'Unknown', 0, 0
FROM (VALUES (-1, 'N/A-1', N'Unknown account'), (-2, 'N/A-2', N'Not applicable'))
    AS v (account_key, account_code, account_name)
WHERE NOT EXISTS (SELECT 1 FROM dwh.dim_account AS a WHERE a.account_key = v.account_key);
SET IDENTITY_INSERT dwh.dim_account OFF;

SET IDENTITY_INSERT dwh.dim_cost_center ON;
INSERT INTO dwh.dim_cost_center
    (cost_center_key, cost_center_code, cost_center_name, is_active, row_hash, valid_from, valid_to, is_current)
SELECT v.cost_center_key, v.cost_center_code, v.cost_center_name, 1, 0x00, '1900-01-01', '9999-12-31', 1
FROM (VALUES (-1, 'N/A-1', N'Unknown cost center'), (-2, 'N/A-2', N'Not applicable'))
    AS v (cost_center_key, cost_center_code, cost_center_name)
WHERE NOT EXISTS (SELECT 1 FROM dwh.dim_cost_center AS c WHERE c.cost_center_key = v.cost_center_key);
SET IDENTITY_INSERT dwh.dim_cost_center OFF;

SET IDENTITY_INSERT dwh.dim_customer ON;
INSERT INTO dwh.dim_customer (customer_key, customer_code, customer_name)
SELECT -1, 'N/A-1', N'Unknown customer'
WHERE NOT EXISTS (SELECT 1 FROM dwh.dim_customer WHERE customer_key = -1);
SET IDENTITY_INSERT dwh.dim_customer OFF;

SET IDENTITY_INSERT dwh.dim_vendor ON;
INSERT INTO dwh.dim_vendor (vendor_key, vendor_code, vendor_name)
SELECT -1, 'N/A-1', N'Unknown vendor'
WHERE NOT EXISTS (SELECT 1 FROM dwh.dim_vendor WHERE vendor_key = -1);
SET IDENTITY_INSERT dwh.dim_vendor OFF;