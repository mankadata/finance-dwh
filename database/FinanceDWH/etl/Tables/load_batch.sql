-- One row per pipeline run (ingestion + transformation).
CREATE TABLE etl.load_batch
(
    batch_id       INT            IDENTITY(1, 1) NOT NULL,
    started_at     DATETIME2(3)   NOT NULL CONSTRAINT df_load_batch_started_at   DEFAULT (SYSUTCDATETIME()),
    finished_at    DATETIME2(3)   NULL,
    status         VARCHAR(20)    NOT NULL CONSTRAINT df_load_batch_status       DEFAULT ('Running'),
    triggered_by   NVARCHAR(128)  NOT NULL CONSTRAINT df_load_batch_triggered_by DEFAULT (SUSER_SNAME()),
    error_message  NVARCHAR(4000) NULL,
    CONSTRAINT pk_load_batch PRIMARY KEY CLUSTERED (batch_id),
    CONSTRAINT ck_load_batch_status CHECK (status IN ('Running', 'Succeeded', 'Failed'))
);