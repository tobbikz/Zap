SELECT table_name FROM information_schema.tables
WHERE table_schema = '{schema}' AND table_type = '{table_type}' ORDER BY 1
