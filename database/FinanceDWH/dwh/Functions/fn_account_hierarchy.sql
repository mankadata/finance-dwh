-- Chart of accounts hierarchy with the full path of every account (class > group > account).
-- Recursive CTE: the anchor selects the top level, the recursive part adds one level per step.
CREATE FUNCTION dwh.fn_account_hierarchy ()
RETURNS TABLE
AS
RETURN
WITH tree AS (
    SELECT account_code, account_name, account_type, account_level, parent_account_code,
           account_code                         AS class_code,
           CAST(account_code AS NVARCHAR(400))  AS code_path,
           CAST(account_name AS NVARCHAR(1000)) AS name_path
    FROM dwh.dim_account
    WHERE parent_account_code IS NULL
      AND account_key > 0

    UNION ALL

    SELECT c.account_code, c.account_name, c.account_type, c.account_level, c.parent_account_code,
           t.class_code,
           CAST(t.code_path + N' > ' + c.account_code AS NVARCHAR(400)),
           CAST(t.name_path + N' > ' + c.account_name AS NVARCHAR(1000))
    FROM dwh.dim_account AS c
    JOIN tree AS t ON c.parent_account_code = t.account_code
)
SELECT account_code, account_name, account_type, account_level, parent_account_code,
       class_code, code_path, name_path
FROM tree;
