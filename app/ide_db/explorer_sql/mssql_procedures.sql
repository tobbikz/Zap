SELECT o.name FROM sys.objects o
JOIN sys.schemas s ON s.schema_id = o.schema_id
WHERE s.name = '{schema}' AND o.type IN ('P','PC')
ORDER BY 1
