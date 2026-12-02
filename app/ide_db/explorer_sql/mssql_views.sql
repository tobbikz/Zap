SELECT v.name FROM sys.views v JOIN sys.schemas s ON s.schema_id = v.schema_id
WHERE s.name = '{schema}' ORDER BY 1
