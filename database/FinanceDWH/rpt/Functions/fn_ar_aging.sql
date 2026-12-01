-- Open customer invoices at a given date, with aging buckets (days past due).
-- OUTER APPLY sums the receipts of each invoice up to that date.
CREATE FUNCTION rpt.fn_ar_aging (@as_of DATE)
RETURNS TABLE
AS
RETURN
WITH open_items AS (
    SELECT
        i.invoice_no,
        i.customer_key,
        i.currency,
        i.gross_amount_tc,
        i.gross_amount_tc - ISNULL(p.paid_tc, 0) AS open_amount_tc,
        due.full_date                            AS due_date,
        DATEDIFF(DAY, due.full_date, @as_of)     AS days_past_due
    FROM dwh.fct_ar_invoice AS i
    JOIN dwh.dim_date AS inv ON inv.date_key = i.invoice_date_key
    JOIN dwh.dim_date AS due ON due.date_key = i.due_date_key
    OUTER APPLY (
        SELECT SUM(r.amount_tc) AS paid_tc
        FROM dwh.fct_ar_receipt AS r
        JOIN dwh.dim_date AS rd ON rd.date_key = r.receipt_date_key
        WHERE r.invoice_no = i.invoice_no
          AND rd.full_date <= @as_of
    ) AS p
    WHERE inv.full_date <= @as_of
)
SELECT
    o.invoice_no,
    c.customer_code,
    c.customer_name,
    o.currency,
    o.gross_amount_tc,
    o.open_amount_tc,
    o.due_date,
    o.days_past_due,
    CASE WHEN o.days_past_due <= 0  THEN 'Not due'
         WHEN o.days_past_due <= 30 THEN '1-30'
         WHEN o.days_past_due <= 60 THEN '31-60'
         WHEN o.days_past_due <= 90 THEN '61-90'
         ELSE '90+' END AS aging_bucket
FROM open_items AS o
JOIN dwh.dim_customer AS c ON c.customer_key = o.customer_key
WHERE o.open_amount_tc > 0;
