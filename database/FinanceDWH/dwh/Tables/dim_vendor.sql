-- Vendors. SCD type 1. bank_account is sensitive data.
CREATE TABLE dwh.dim_vendor
(
    vendor_key          INT            IDENTITY(1, 1) NOT NULL,
    vendor_code         VARCHAR(10)    NOT NULL,
    vendor_name         NVARCHAR(200)  NOT NULL,
    country_code        CHAR(2)        NULL,
    currency            CHAR(3)        NULL,
    payment_terms_days  SMALLINT       NULL,
    bank_account        VARCHAR(34)    NULL,
    updated_at          DATETIME2(3)   NOT NULL CONSTRAINT df_dim_vendor_updated_at DEFAULT (SYSUTCDATETIME()),
    CONSTRAINT pk_dim_vendor PRIMARY KEY CLUSTERED (vendor_key),
    CONSTRAINT uq_dim_vendor_code UNIQUE (vendor_code),
    CONSTRAINT ck_dim_vendor_terms CHECK (payment_terms_days >= 0)
);
