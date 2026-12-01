-- Writes the "step started" row of the load log and returns its id.
CREATE PROCEDURE etl.usp_log_start
    @batch_id       INT,
    @step_name      NVARCHAR(100),
    @target_object  NVARCHAR(256),
    @log_id         INT OUTPUT
AS
BEGIN
    SET NOCOUNT ON;

    INSERT INTO etl.load_log (batch_id, step_name, target_object)
    VALUES (@batch_id, @step_name, @target_object);

    SET @log_id = CAST(SCOPE_IDENTITY() AS INT);
END;
