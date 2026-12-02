SELECT kc.name + '|' + STRING_AGG(c.name, ',')
FROM sys.key_constraints kc
JOIN sys.index_columns ic ON ic.object_id = kc.parent_object_id AND ic.index_id = kc.unique_index_id
JOIN sys.columns c ON c.object_id = ic.object_id AND c.column_id = ic.column_id
JOIN sys.tables t ON t.object_id = kc.parent_object_id
JOIN sys.schemas s ON s.schema_id = t.schema_id
WHERE s.name = '{schema}' AND kc.type = '{mssql_kind}'
GROUP BY kc.name ORDER BY 1
