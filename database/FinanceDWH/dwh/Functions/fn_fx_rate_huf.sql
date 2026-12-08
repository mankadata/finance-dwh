-- HUF value of one unit of a currency on a given day ("as of" lookup).
-- The ECB publishes rates against EUR on working days only, so the function takes the latest
-- rate on or before @as_of (weekends and holidays use the previous working day) and returns
-- the date it used. Cross rate: HUF per unit = (HUF per EUR) / (currency per EUR).
CREATE FUNCTION dwh.fn_fx_rate_huf (@currency CHAR(3), @as_of DATE)
RETURNS TABLE
AS
RETURN
SELECT
    @currency AS currency,
    @as_of    AS as_of,
    huf.rate_date,
    CAST(CASE @currency
             WHEN 'HUF' THEN 1
             WHEN 'EUR' THEN huf.rate_per_eur
             ELSE huf.rate_per_eur / cur.rate_per_eur
         END AS DECIMAL(19, 6)) AS huf_per_unit
FROM (VALUES (1)) AS one_row (n)
OUTER APPLY (
    SELECT TOP (1) r.rate_date, r.rate_per_eur
    FROM dwh.fx_rate AS r
    WHERE r.currency = 'HUF'
      AND r.rate_date <= @as_of
    ORDER BY r.rate_date DESC
) AS huf
OUTER APPLY (
    SELECT TOP (1) r.rate_per_eur
    FROM dwh.fx_rate AS r
    WHERE r.currency = @currency
      AND r.rate_date <= @as_of
    ORDER BY r.rate_date DESC
) AS cur;
