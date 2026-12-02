SELECT query_id, user, elapsed, read_rows, written_rows, memory_usage,
  left(query, 160) AS query
FROM system.processes
ORDER BY elapsed DESC;
