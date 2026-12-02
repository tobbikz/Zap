SELECT CONCAT(index_name, '|', GROUP_CONCAT(column_name ORDER BY seq_in_index))
FROM information_schema.statistics
WHERE table_schema = '{schema}'
GROUP BY index_name ORDER BY 1
