-- Customer invoices: one row per invoice (receivables and aging).
CREATE TABLE dwh.fct_ar_invoice
(
    invoice_no        VARCHAR(30)    NOT NULL,
    customer_key      INT            NOT NULL,
    invoice_date_key  INT            NOT NULL,
    due_date_key      INT            NOT NULL,
    currency          CHAR(3)        NOT NULL,
    net_amount_tc     DECIMAL(19, 2) NOT NULL,
    vat_amount_tc     DECIMAL(19, 2) NOT NULL,
    gross_amount_tc   DECIMAL(19, 2) NOT NULL,
    fx_rate           DECIMAL(12, 4) NOT NULL,  -- HUF per transaction currency unit at invoice date
    gross_amount_huf  AS (CAST(gross_amount_tc * fx_rate AS DECIMAL(19, 2))) PERSISTED,
    load_batch_id     INT            NOT NULL,
    CONSTRAINT pk_fct_ar_invoice PRIMARY KEY CLUSTERED (invoice_no),
    CONSTRAINT fk_fct_ar_invoice_customer FOREIGN KEY (customer_key) REFERENCES dwh.dim_customer (customer_key),
    CONSTRAINT fk_fct_ar_invoice_invoice_date FOREIGN KEY (invoice_date_key) REFERENCES dwh.dim_date (date_key),
    CONSTRAINT fk_fct_ar_invoice_due_date FOREIGN KEY (due_date_key) REFERENCES dwh.dim_date (date_key),
    -- gross = net + VAT, allowing 0.01 for rounding of foreign currency amounts
    CONSTRAINT ck_fct_ar_invoice_gross CHECK (ABS(gross_amount_tc - net_amount_tc - vat_amount_tc) <= 0.01)
);
