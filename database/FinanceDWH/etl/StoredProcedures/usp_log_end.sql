-- Closes a load log row with its result: status, affected rows, error message.
CREATE PROCEDURE etl.usp_log_end
    @log_id         INT,
    @status         VARCHAR(20),
    @rows_affected  INT            = NULL,
    @error_message  NVARCHAR(4000) = NULL
AS
BEGIN
    SET NOCOUNT ON;

    UPDATE etl.load_log
    SET status        = @status,
        rows_affected = @rows_affected,
        error_message = @error_message,
        finished_at   = SYSUTCDATETIME()
    WHERE log_id = @log_id;
END;
