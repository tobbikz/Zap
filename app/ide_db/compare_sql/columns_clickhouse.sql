SELECT name || '|' || type || '|NO' FROM system.columns
WHERE database = '{schema}' AND table = '{table}' ORDER BY position
