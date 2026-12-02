SELECT session_id, login_name, host_name, status, program_name,
  cpu_time, memory_usage, total_elapsed_time
FROM sys.dm_exec_sessions
WHERE is_user_process = 1
ORDER BY cpu_time DESC;
