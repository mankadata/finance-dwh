-- Step 4a: load the dimensions once and check the result
USE FinanceDWH;

DECLARE @batch_id INT;
INSERT INTO etl.load_batch (status) VALUES ('Running');
SET @batch_id = SCOPE_IDENTITY();

EXEC dwh.usp_load_dim_account     @batch_id;
EXEC dwh.usp_load_dim_customer    @batch_id;
EXEC dwh.usp_load_dim_vendor      @batch_id;
EXEC dwh.usp_load_dim_cost_center @batch_id;

UPDATE etl.load_batch SET status = 'Succeeded', finished_at = SYSUTCDATETIME() WHERE batch_id = @batch_id;

-- Log of this run
SELECT step_name, status, rows_affected, DATEDIFF(MILLISECOND, started_at, finished_at) AS ms
FROM etl.load_log WHERE batch_id = @batch_id ORDER BY log_id;

-- SCD2: cost centers with more than one version (manager changes)
SELECT cost_center_code, cost_center_name, manager_name, valid_from, valid_to, is_current
FROM dwh.dim_cost_center
WHERE cost_center_code IN (
    SELECT cost_center_code FROM dwh.dim_cost_center GROUP BY cost_center_code HAVING COUNT(*) > 1)
ORDER BY cost_center_code, valid_from;