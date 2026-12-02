SELECT name || '|' || "type" || '|' ||
CASE WHEN "notnull" = 0 THEN 'YES' ELSE 'NO' END
FROM pragma_table_info('{table}')
