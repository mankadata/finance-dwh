-- Customer receipts matched to an invoice. Unmatched receipts are rejected by data quality checks.
CREATE TABLE dwh.fct_ar_receipt
(
    receipt_id        VARCHAR(20)    NOT NULL,
    receipt_date_key  INT            NOT NULL,
    customer_key      INT            NOT NULL,
    invoice_no        VARCHAR(30)    NOT NULL,
    currency          CHAR(3)        NOT NULL,
    amount_tc         DECIMAL(19, 2) NOT NULL,
    load_batch_id     INT            NOT NULL,
    CONSTRAINT pk_fct_ar_receipt PRIMARY KEY CLUSTERED (receipt_id),
    CONSTRAINT fk_fct_ar_receipt_date FOREIGN KEY (receipt_date_key) REFERENCES dwh.dim_date (date_key),
    CONSTRAINT fk_fct_ar_receipt_customer FOREIGN KEY (customer_key) REFERENCES dwh.dim_customer (customer_key),
    CONSTRAINT fk_fct_ar_receipt_invoice FOREIGN KEY (invoice_no) REFERENCES dwh.fct_ar_invoice (invoice_no),
    CONSTRAINT ck_fct_ar_receipt_amount CHECK (amount_tc > 0)
);
