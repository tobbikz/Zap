SELECT c.name + '|' + t.name + '|' +
CASE WHEN c.is_nullable = 1 THEN 'YES' ELSE 'NO' END
FROM sys.columns c
JOIN sys.types t ON t.user_type_id = c.user_type_id
JOIN sys.tables tb ON tb.object_id = c.object_id
JOIN sys.schemas s ON s.schema_id = tb.schema_id
WHERE s.name = '{schema}' AND tb.name = '{table}' ORDER BY c.column_id
