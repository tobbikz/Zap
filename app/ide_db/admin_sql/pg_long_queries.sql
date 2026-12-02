SELECT pid, usename, datname, state,
  now() - query_start AS duration,
  left(query, 120) AS query
FROM pg_stat_activity
WHERE state <> 'idle'
  AND pid <> pg_backend_pid()
  AND query_start < now() - interval '5 seconds'
ORDER BY query_start
LIMIT 50;
