SELECT CONCAT(tc.constraint_name, '|',
GROUP_CONCAT(kcu.column_name ORDER BY kcu.ordinal_position))
FROM information_schema.table_constraints tc
JOIN information_schema.key_column_usage kcu
  ON tc.constraint_name = kcu.constraint_name
 AND tc.table_schema = kcu.table_schema
WHERE tc.table_schema = '{schema}' AND tc.constraint_type = '{kind}'
GROUP BY tc.constraint_name ORDER BY 1
