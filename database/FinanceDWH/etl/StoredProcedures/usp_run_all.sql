-- Orchestrator: runs every load step of the warehouse in dependency order within one batch.
-- Pass the batch id of the staging load to keep ingestion and transformation in one run;
-- without it a new batch is started. Every step is re-runnable, so a failed run can be restarted.
CREATE PROCEDURE etl.usp_run_all
    @batch_id INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    IF @batch_id IS NULL
    BEGIN
        INSERT INTO etl.load_batch (status) VALUES ('Running');
        SET @batch_id = CAST(SCOPE_IDENTITY() AS INT);
    END;

    BEGIN TRY
        -- 1. dimensions
        EXEC dwh.usp_load_dim_account     @batch_id;
        EXEC dwh.usp_load_dim_customer    @batch_id;
        EXEC dwh.usp_load_dim_vendor      @batch_id;
        EXEC dwh.usp_load_dim_cost_center @batch_id;
        EXEC dwh.usp_load_fx_rate         @batch_id;  -- reference data: ECB rates

        -- 2. data quality (needs the dimensions, must run before the facts)
        EXEC dq.usp_check_gl_journal_lines @batch_id;

        -- 3. facts
        EXEC dwh.usp_load_fct_gl_entries @batch_id;
        EXEC dwh.usp_load_fct_ar         @batch_id;
        EXEC dwh.usp_load_fct_budget     @batch_id;

        UPDATE etl.load_batch
        SET status = 'Succeeded', finished_at = SYSUTCDATETIME()
        WHERE batch_id = @batch_id;
    END TRY
    BEGIN CATCH
        DECLARE @error NVARCHAR(4000) = ERROR_MESSAGE();
        UPDATE etl.load_batch
        SET status = 'Failed', finished_at = SYSUTCDATETIME(), error_message = @error
        WHERE batch_id = @batch_id;
        THROW;
    END CATCH;

    SELECT @batch_id AS batch_id;
END;
