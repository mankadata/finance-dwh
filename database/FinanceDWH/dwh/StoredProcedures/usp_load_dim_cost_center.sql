-- Loads cost centers as SCD type 2 from the monthly snapshots.
-- Snapshots newer than the latest loaded version are processed month by month, in order:
--   1. a changed attribute (detected by hash) closes the current version (valid_to = day before)
--   2. new cost centers and changed ones get a new current version (valid_from = snapshot month)
CREATE PROCEDURE dwh.usp_load_dim_cost_center
    @batch_id INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @log_id INT, @rows INT = 0, @month CHAR(7), @valid_from DATE;
    EXEC etl.usp_log_start @batch_id, N'load dim_cost_center (SCD2)', N'dwh.dim_cost_center', @log_id OUTPUT;

    BEGIN TRY
        BEGIN TRANSACTION;

        DECLARE @last_loaded DATE = (
            SELECT MAX(valid_from) FROM dwh.dim_cost_center WHERE cost_center_key > 0
        );

        -- The cursor only walks the months (ordered history); each month is processed set-based.
        DECLARE month_cursor CURSOR LOCAL FAST_FORWARD FOR
            SELECT DISTINCT snapshot_month
            FROM stg.cost_centers
            WHERE CAST(snapshot_month + '-01' AS DATE) > ISNULL(@last_loaded, '1900-01-01')
            ORDER BY snapshot_month;

        OPEN month_cursor;
        FETCH NEXT FROM month_cursor INTO @month;

        WHILE @@FETCH_STATUS = 0
        BEGIN
            SET @valid_from = CAST(@month + '-01' AS DATE);

            DROP TABLE IF EXISTS #snapshot;
            SELECT
                cost_center_code,
                cost_center_name,
                department,
                manager_name,
                is_active,
                HASHBYTES('SHA2_256', CONCAT_WS('|', cost_center_name, ISNULL(department, N''),
                          ISNULL(manager_name, N''), CAST(is_active AS CHAR(1)))) AS row_hash
            INTO #snapshot
            FROM stg.cost_centers
            WHERE snapshot_month = @month;

            -- 1. close the current version of every changed cost center
            UPDATE d
            SET valid_to   = DATEADD(DAY, -1, @valid_from),
                is_current = 0
            FROM dwh.dim_cost_center AS d
            JOIN #snapshot AS s ON s.cost_center_code = d.cost_center_code
            WHERE d.is_current = 1
              AND d.row_hash <> s.row_hash;
            SET @rows += @@ROWCOUNT;

            -- 2. insert a new current version for new and changed cost centers
            INSERT INTO dwh.dim_cost_center
                (cost_center_code, cost_center_name, department, manager_name, is_active, row_hash, valid_from)
            SELECT s.cost_center_code, s.cost_center_name, s.department, s.manager_name, s.is_active,
                   s.row_hash, @valid_from
            FROM #snapshot AS s
            WHERE NOT EXISTS (
                SELECT 1 FROM dwh.dim_cost_center AS d
                WHERE d.cost_center_code = s.cost_center_code AND d.is_current = 1
            );
            SET @rows += @@ROWCOUNT;

            FETCH NEXT FROM month_cursor INTO @month;
        END;

        CLOSE month_cursor;
        DEALLOCATE month_cursor;

        COMMIT;
        EXEC etl.usp_log_end @log_id, 'Succeeded', @rows;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> 0 ROLLBACK;
        DECLARE @error NVARCHAR(4000) = ERROR_MESSAGE();
        EXEC etl.usp_log_end @log_id, 'Failed', NULL, @error;
        THROW;
    END CATCH;
END;
