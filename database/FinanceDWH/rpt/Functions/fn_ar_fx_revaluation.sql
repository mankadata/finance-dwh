-- Month-end FX revaluation of open customer invoices in foreign currency.
-- An open EUR invoice was booked at the rate of the invoice date. At month end, accounting
-- revalues it at the closing rate: the difference is an unrealized FX gain (+) or loss (-).
CREATE FUNCTION rpt.fn_ar_fx_revaluation (@as_of DATE)
RETURNS TABLE
AS
RETURN
SELECT
    a.invoice_no,
    a.customer_code,
    a.currency,
    a.open_amount_tc,
    i.fx_rate                                                     AS booked_rate,
    r.huf_per_unit                                                AS closing_rate,
    r.rate_date                                                   AS closing_rate_date,
    CAST(a.open_amount_tc * i.fx_rate AS DECIMAL(19, 2))          AS open_huf_booked,
    CAST(a.open_amount_tc * r.huf_per_unit AS DECIMAL(19, 2))     AS open_huf_closing,
    CAST(a.open_amount_tc * (r.huf_per_unit - i.fx_rate) AS DECIMAL(19, 2)) AS unrealized_fx_huf
FROM rpt.fn_ar_aging(@as_of) AS a
JOIN dwh.fct_ar_invoice AS i
    ON i.invoice_no = a.invoice_no
CROSS APPLY dwh.fn_fx_rate_huf(a.currency, @as_of) AS r
WHERE a.currency <> 'HUF';
