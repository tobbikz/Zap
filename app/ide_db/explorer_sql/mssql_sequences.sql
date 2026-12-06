SELECT seq.name FROM sys.sequences seq
JOIN sys.schemas s ON s.schema_id = seq.schema_id
WHERE s.name = '{schema}'
ORDER BY 1
