SELECT datname, count(*) AS backends,
  count(*) FILTER (WHERE state = 'active') AS active,
  count(*) FILTER (WHERE state = 'idle') AS idle
FROM pg_stat_activity
WHERE datname IS NOT NULL
GROUP BY 1
ORDER BY backends DESC;
