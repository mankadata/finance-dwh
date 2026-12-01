-- Trial balance report for the end of a month, with subtotals per account type and a grand total.
-- Example: EXEC rpt.usp_trial_balance @period = '2025-06';
CREATE PROCEDURE rpt.usp_trial_balance
    @period CHAR(7)  -- YYYY-MM
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @period_end DATE = EOMONTH(TRY_CAST(@period + '-01' AS DATE));

    IF @period_end IS NULL
        THROW 50001, N'@period must be in YYYY-MM format, e.g. 2025-06.', 1;

    SELECT
        CASE WHEN GROUPING(tb.account_type) = 1 THEN N'TOTAL' ELSE tb.account_type END AS account_type,
        CASE WHEN GROUPING(tb.account_type) = 1 THEN NULL
             WHEN GROUPING(tb.account_code) = 1 THEN N'Subtotal'
             ELSE tb.account_code END                                                   AS account_code,
        CASE WHEN GROUPING(tb.account_code) = 1 THEN NULL ELSE MAX(tb.account_name) END AS account_name,
        SUM(tb.debit_huf)   AS debit_huf,
        SUM(tb.credit_huf)  AS credit_huf,
        SUM(tb.balance_huf) AS balance_huf
    FROM rpt.fn_trial_balance(@period_end) AS tb
    GROUP BY GROUPING SETS ((tb.account_type, tb.account_code), (tb.account_type), ())
    ORDER BY GROUPING(tb.account_type), tb.account_type, GROUPING(tb.account_code), tb.account_code;
END;
