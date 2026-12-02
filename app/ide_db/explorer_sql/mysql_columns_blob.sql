SELECT CONCAT(table_name, ':', GROUP_CONCAT(column_name ORDER BY ordinal_position))
FROM information_schema.columns
WHERE table_schema = '{schema}'
GROUP BY table_name ORDER BY 1
