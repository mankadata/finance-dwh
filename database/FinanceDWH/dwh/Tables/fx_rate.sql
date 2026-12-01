-- Daily ECB reference rates: 1 EUR = rate_per_eur units of currency.
CREATE TABLE dwh.fx_rate
(
    rate_date     DATE           NOT NULL,
    currency      CHAR(3)        NOT NULL,
    rate_per_eur  DECIMAL(12, 4) NOT NULL,
    CONSTRAINT pk_fx_rate PRIMARY KEY CLUSTERED (rate_date, currency),
    CONSTRAINT ck_fx_rate_positive CHECK (rate_per_eur > 0)
);
