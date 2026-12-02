SELECT r.session_id, r.blocking_session_id, DB_NAME(r.database_id) AS [database],
  r.wait_type, r.wait_time, r.status, r.command,
  LEFT(t.text, 160) AS query, s.login_name, s.host_name
FROM sys.dm_exec_requests r
JOIN sys.dm_exec_sessions s ON s.session_id = r.session_id
OUTER APPLY sys.dm_exec_sql_text(r.sql_handle) t
WHERE r.blocking_session_id <> 0
ORDER BY r.wait_time DESC;
