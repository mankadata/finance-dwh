-- Calendar dimension, one row per day. Filled by the post-deployment script.
CREATE TABLE dwh.dim_date
(
    date_key       INT          NOT NULL,  -- yyyymmdd, e.g. 20240315
    full_date      DATE         NOT NULL,
    year_no        SMALLINT     NOT NULL,
    quarter_no     TINYINT      NOT NULL,
    month_no       TINYINT      NOT NULL,
    month_name     VARCHAR(10)  NOT NULL,
    year_month     CHAR(7)      NOT NULL,  -- 2024-03
    day_of_month   TINYINT      NOT NULL,
    iso_weekday    TINYINT      NOT NULL,  -- 1 = Monday ... 7 = Sunday
    is_weekend     BIT          NOT NULL,
    month_start    DATE         NOT NULL,
    month_end      DATE         NOT NULL,
    CONSTRAINT pk_dim_date PRIMARY KEY CLUSTERED (date_key),
    CONSTRAINT uq_dim_date_full_date UNIQUE (full_date)
);
