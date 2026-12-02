SELECT p.pid, a.usename, p.datname, p.relid::regclass AS relation,
  p.phase, p.heap_blks_total, p.heap_blks_scanned, p.heap_blks_vacuumed,
  left(a.query, 80) AS query
FROM pg_stat_progress_vacuum p
LEFT JOIN pg_stat_activity a ON a.pid = p.pid;
