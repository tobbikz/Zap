SELECT TOP 25 wait_type, waiting_tasks_count, wait_time_ms, signal_wait_time_ms,
  wait_time_ms - signal_wait_time_ms AS resource_wait_ms
FROM sys.dm_os_wait_stats
WHERE wait_type NOT LIKE 'SLEEP%'
  AND wait_type NOT LIKE 'BROKER%'
ORDER BY wait_time_ms DESC;
