-- Step 1 check: is the local SQL Server ready?

-- 1. Version and edition
SELECT
    SERVERPROPERTY('ProductVersion')     AS product_version,
    SERVERPROPERTY('ProductUpdateLevel') AS cumulative_update,
    SERVERPROPERTY('Edition')            AS edition;

-- 2. Databases on the server (only system databases yet)
SELECT name, compatibility_level, create_date
FROM sys.databases
ORDER BY database_id;

-- 3. SQL Server Agent - expect at least one row
SELECT DISTINCT program_name
FROM sys.dm_exec_sessions
WHERE program_name LIKE N'SQLAgent%';