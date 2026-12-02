SELECT
  CASE WHEN a.backend_type = 'client backend' THEN 'client' ELSE 'worker' END AS class,
  a.pid,
  coalesce(a.usename, '—') AS usename,
  coalesce(a.datname, '—') AS datname,
  coalesce(nullif(a.application_name, ''), '—') AS app,
  a.backend_type,
  coalesce(a.state, '—') AS state,
  coalesce(a.wait_event, a.wait_event_type, '—') AS wait,
  left(coalesce(a.query, ''), 120) AS query
FROM pg_stat_activity a
WHERE a.pid <> pg_backend_pid()
  AND (
    a.backend_type = 'client backend'
    OR a.state = 'active'
    OR coalesce(a.wait_event_type, '') <> 'Activity'
  )
ORDER BY
  CASE WHEN a.backend_type = 'client backend' THEN 0 ELSE 1 END,
  CASE a.state
    WHEN 'active' THEN 0
    WHEN 'idle in transaction' THEN 1
    WHEN 'idle in transaction (aborted)' THEN 1
    WHEN 'idle' THEN 2
    ELSE 3
  END,
  a.query_start DESC NULLS LAST;
