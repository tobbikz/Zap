SELECT CONCAT(constraint_name, '|',
GROUP_CONCAT(CONCAT(column_name, '→', referenced_table_name, '.', referenced_column_name)
  ORDER BY ordinal_position SEPARATOR ','))
FROM information_schema.key_column_usage
WHERE table_schema = '{schema}'
  AND referenced_table_name IS NOT NULL
GROUP BY constraint_name
ORDER BY 1
