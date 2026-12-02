SELECT l.locktype, l.mode, l.granted, l.pid, a.usename, a.datname,
  c.relname AS relation, left(a.query, 100) AS query
FROM pg_locks l
LEFT JOIN pg_stat_activity a ON a.pid = l.pid
LEFT JOIN pg_class c ON c.oid = l.relation
WHERE l.pid IS DISTINCT FROM pg_backend_pid()
ORDER BY l.granted, l.pid;
