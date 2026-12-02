SELECT 'version' AS metric, VERSION() AS value
UNION ALL SELECT 'database', DATABASE()
UNION ALL SELECT 'user', CURRENT_USER()
UNION ALL SELECT 'threads_connected',
  (SELECT VARIABLE_VALUE FROM performance_schema.global_status
   WHERE VARIABLE_NAME = 'Threads_connected' LIMIT 1);
