SELECT name FROM system.tables WHERE database = '{schema}'
AND engine NOT LIKE '%View' ORDER BY 1
