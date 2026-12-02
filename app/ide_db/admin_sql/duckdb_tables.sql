SELECT table_schema, table_name, table_type FROM information_schema.tables
 WHERE table_schema NOT IN ('information_schema','pg_catalog') ORDER BY 1, 2;
