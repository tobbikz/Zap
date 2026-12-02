SELECT fk.name + '|' +
STRING_AGG(c1.name, ',') + '→' + OBJECT_NAME(fk.referenced_object_id)
FROM sys.foreign_keys fk
JOIN sys.foreign_key_columns fkc ON fkc.constraint_object_id = fk.object_id
JOIN sys.columns c1 ON c1.object_id = fkc.parent_object_id AND c1.column_id = fkc.parent_column_id
JOIN sys.tables t ON t.object_id = fk.parent_object_id
JOIN sys.schemas s ON s.schema_id = t.schema_id
WHERE s.name = '{schema}'
GROUP BY fk.name, fk.referenced_object_id
ORDER BY 1
