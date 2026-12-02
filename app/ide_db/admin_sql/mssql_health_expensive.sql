SELECT TOP 25
  qs.total_worker_time / 1000 AS total_cpu_ms,
  qs.execution_count,
  qs.total_elapsed_time / 1000 AS total_elapsed_ms,
  qs.total_logical_reads,
  LEFT(st.text, 160) AS query
FROM sys.dm_exec_query_stats qs
CROSS APPLY sys.dm_exec_sql_text(qs.sql_handle) st
ORDER BY qs.total_worker_time DESC;
