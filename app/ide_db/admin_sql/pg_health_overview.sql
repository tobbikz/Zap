SELECT metric, value FROM (
  SELECT 1 AS ord, 'databases' AS metric, count(*)::text AS value FROM pg_database WHERE NOT datistemplate
  UNION ALL
  SELECT 2, 'max_connections', current_setting('max_connections')
  UNION ALL
  SELECT 3, 'backends', count(*)::text FROM pg_stat_activity
  UNION ALL
  SELECT 4, 'active', count(*)::text FROM pg_stat_activity WHERE state = 'active'
  UNION ALL
  SELECT 5, 'waiting', count(*)::text FROM pg_stat_activity WHERE wait_event_type IS NOT NULL AND state <> 'idle'
  UNION ALL
  SELECT 6, 'idle_in_xact', count(*)::text FROM pg_stat_activity WHERE state = 'idle in transaction'
) x ORDER BY ord;
