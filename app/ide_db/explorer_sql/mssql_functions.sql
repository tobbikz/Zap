SELECT o.name FROM sys.objects o
JOIN sys.schemas s ON s.schema_id = o.schema_id
WHERE s.name = '{schema}' AND o.type IN ('FN','IF','TF','FS','FT')
ORDER BY 1
