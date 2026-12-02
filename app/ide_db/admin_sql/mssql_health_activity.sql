SELECT
  s.session_id, s.login_name, DB_NAME(r.database_id) AS [database],
  s.host_name, s.program_name, s.status AS session_status,
  r.status AS request_status, r.command, r.wait_type, r.wait_time,
  r.blocking_session_id, r.cpu_time, r.total_elapsed_time,
  LEFT(t.text, 160) AS query
FROM sys.dm_exec_sessions s
LEFT JOIN sys.dm_exec_requests r ON r.session_id = s.session_id
OUTER APPLY sys.dm_exec_sql_text(r.sql_handle) t
WHERE s.is_user_process = 1
ORDER BY CASE WHEN r.session_id IS NULL THEN 1 ELSE 0 END, r.total_elapsed_time DESC;
