SELECT name AS index_name, tbl_name AS table_name, sql
FROM sqlite_master WHERE type = 'index' AND name NOT LIKE 'sqlite_%'
ORDER BY 1;
