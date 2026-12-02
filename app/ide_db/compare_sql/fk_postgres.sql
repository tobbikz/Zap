SELECT tc.constraint_name || '|' ||
string_agg(kcu.column_name, ',' ORDER BY kcu.ordinal_position) || '→' ||
ccu.table_name || '(' ||
string_agg(ccu.column_name, ',' ORDER BY kcu.ordinal_position) || ')'
FROM information_schema.table_constraints tc
JOIN information_schema.key_column_usage kcu
  ON tc.constraint_name = kcu.constraint_name
 AND tc.table_schema = kcu.table_schema
JOIN information_schema.constraint_column_usage ccu
  ON ccu.constraint_name = tc.constraint_name
 AND ccu.constraint_schema = tc.constraint_schema
WHERE tc.constraint_type = 'FOREIGN KEY'
  AND tc.table_schema = '{schema}'
GROUP BY tc.constraint_name, ccu.table_name
ORDER BY 1
