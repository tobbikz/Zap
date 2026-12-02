SELECT metric, value FROM (
  SELECT 1 AS ord, 'user_sessions' AS metric,
    CAST(COUNT(*) AS nvarchar(32)) AS value
  FROM sys.dm_exec_sessions WHERE is_user_process = 1
  UNION ALL
  SELECT 2, 'active_requests',
    CAST(COUNT(*) AS nvarchar(32))
  FROM sys.dm_exec_requests WHERE session_id > 50
  UNION ALL
  SELECT 3, 'blocked_requests',
    CAST(SUM(CASE WHEN blocking_session_id <> 0 THEN 1 ELSE 0 END) AS nvarchar(32))
  FROM sys.dm_exec_requests WHERE session_id > 50
  UNION ALL
  SELECT 4, 'batch_requests_sec',
    CAST(cntr_value AS nvarchar(32))
  FROM sys.dm_os_performance_counters
  WHERE counter_name = 'Batch Requests/sec' AND instance_name = ''
  UNION ALL
  SELECT 5, 'page_life_expectancy',
    CAST(cntr_value AS nvarchar(32))
  FROM sys.dm_os_performance_counters
  WHERE counter_name = 'Page life expectancy' AND object_name LIKE '%Buffer Manager%'
  UNION ALL
  SELECT 6, 'total_server_memory_kb',
    CAST(cntr_value AS nvarchar(32))
  FROM sys.dm_os_performance_counters
  WHERE counter_name = 'Total Server Memory (KB)'
) x ORDER BY ord;
