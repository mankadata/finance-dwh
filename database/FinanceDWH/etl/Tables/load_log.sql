-- One row per step of a run: which object was loaded, how many rows, how long, did it fail.
CREATE TABLE etl.load_log
(
    log_id         INT            IDENTITY(1, 1) NOT NULL,
    batch_id       INT            NOT NULL,
    step_name      NVARCHAR(100)  NOT NULL,
    target_object  NVARCHAR(256)  NULL,
    status         VARCHAR(20)    NOT NULL CONSTRAINT df_load_log_status     DEFAULT ('Running'),
    rows_affected  INT            NULL,
    started_at     DATETIME2(3)   NOT NULL CONSTRAINT df_load_log_started_at DEFAULT (SYSUTCDATETIME()),
    finished_at    DATETIME2(3)   NULL,
    error_message  NVARCHAR(4000) NULL,
    CONSTRAINT pk_load_log PRIMARY KEY CLUSTERED (log_id),
    CONSTRAINT fk_load_log_batch FOREIGN KEY (batch_id) REFERENCES etl.load_batch (batch_id),
    CONSTRAINT ck_load_log_status CHECK (status IN ('Running', 'Succeeded', 'Failed'))
);