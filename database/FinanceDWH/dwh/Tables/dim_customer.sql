-- Customers. SCD type 1: changes overwrite the row.
CREATE TABLE dwh.dim_customer
(
    customer_key        INT            IDENTITY(1, 1) NOT NULL,
    customer_code       VARCHAR(10)    NOT NULL,
    customer_name       NVARCHAR(200)  NOT NULL,
    country_code        CHAR(2)        NULL,
    currency            CHAR(3)        NULL,
    payment_terms_days  SMALLINT       NULL,
    credit_limit        DECIMAL(19, 2) NULL,
    updated_at          DATETIME2(3)   NOT NULL CONSTRAINT df_dim_customer_updated_at DEFAULT (SYSUTCDATETIME()),
    CONSTRAINT pk_dim_customer PRIMARY KEY CLUSTERED (customer_key),
    CONSTRAINT uq_dim_customer_code UNIQUE (customer_code),
    CONSTRAINT ck_dim_customer_terms CHECK (payment_terms_days >= 0)
);
