-- Trial balance at a given date: total debits, credits and balance per account.
-- Inline table-valued function = a "parameterised view": the optimizer expands it into
-- the calling query, so it is as fast as writing the SELECT by hand.
CREATE FUNCTION rpt.fn_trial_balance (@period_end DATE)
RETURNS TABLE
AS
RETURN
SELECT
    a.account_code,
    a.account_name,
    a.account_type,
    a.statement_type,
    SUM(f.debit_huf)  AS debit_huf,
    SUM(f.credit_huf) AS credit_huf,
    SUM(f.amount_huf) AS balance_huf
FROM dwh.fct_gl_entries AS f
JOIN dwh.dim_account AS a ON a.account_key = f.account_key
WHERE f.posting_date_key <= CONVERT(INT, CONVERT(CHAR(8), @period_end, 112))
GROUP BY a.account_code, a.account_name, a.account_type, a.statement_type;
