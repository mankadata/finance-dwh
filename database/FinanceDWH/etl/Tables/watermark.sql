-- High-water mark per incremental load: the latest source timestamp already processed.
CREATE TABLE etl.watermark
(
    table_name       NVARCHAR(128) NOT NULL,
    watermark_value  DATETIME2(3)  NOT NULL,
    updated_at       DATETIME2(3)  NOT NULL CONSTRAINT df_watermark_updated_at DEFAULT (SYSUTCDATETIME()),
    CONSTRAINT pk_watermark PRIMARY KEY CLUSTERED (table_name)
);