SELECT coalesce(wait_event_type, '(none)') AS wait_event_type,
  coalesce(wait_event, '(none)') AS wait_event,
  count(*) AS backends,
  count(*) FILTER (WHERE state = 'active') AS active
FROM pg_stat_activity
WHERE pid <> pg_backend_pid()
GROUP BY 1, 2
ORDER BY backends DESC
LIMIT 40;
