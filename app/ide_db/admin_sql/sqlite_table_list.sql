SELECT name AS table_name, type FROM sqlite_master
WHERE name NOT LIKE 'sqlite_%' ORDER BY 1;
