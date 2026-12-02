SELECT CONCAT(column_name, '|', column_type, '|', is_nullable)
FROM information_schema.columns
WHERE table_schema = '{schema}' AND table_name = '{table}'
ORDER BY ordinal_position
