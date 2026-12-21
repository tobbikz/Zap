## postgres backup-history
SELECT archived_count, failed_count,
  last_archived_wal, last_archived_time,
  last_failed_wal, last_failed_time,
  stats_reset
FROM pg_stat_archiver;

## postgres extensions-installed
SELECT e.extname AS name,
       e.extversion AS version,
       n.nspname AS schema,
       coalesce(d.description, '') AS description
FROM pg_extension e
JOIN pg_namespace n ON n.oid = e.extnamespace
LEFT JOIN pg_description d
  ON d.objoid = e.oid AND d.classoid = 'pg_extension'::regclass
ORDER BY 1;

## postgres extensions-available
SELECT name, default_version, coalesce(comment, '') AS comment
FROM pg_available_extensions
WHERE installed_version IS NULL
ORDER BY 1;

## postgres health-statements
SELECT left(query, 120) AS query,
       calls,
       round(total_exec_time::numeric, 1) AS total_ms,
       round(mean_exec_time::numeric, 2) AS mean_ms,
       rows
FROM pg_stat_statements
ORDER BY total_exec_time DESC
LIMIT 50;

## postgres roles-users
SELECT r.rolname AS username,
       CASE WHEN r.rolsuper THEN 'superuser' ELSE 'login' END AS kind,
       COALESCE((
         SELECT string_agg(g.rolname, ', ' ORDER BY g.rolname)
         FROM pg_auth_members am
         JOIN pg_roles g ON g.oid = am.roleid
         WHERE am.member = r.oid
       ), '—') AS member_of,
       r.rolconnlimit AS conn_limit
FROM pg_roles r
WHERE r.rolcanlogin
  AND r.rolname NOT LIKE 'pg\_%' ESCAPE '\'
ORDER BY 1;

## postgres roles-cascade
SELECT r.rolname AS role_name,
       CASE WHEN r.rolcanlogin THEN 'login' ELSE 'group' END AS kind,
       COALESCE((
         SELECT string_agg(
           CASE WHEN m.rolcanlogin THEN m.rolname || ' (user)' ELSE m.rolname END,
           ', ' ORDER BY m.rolname)
         FROM pg_auth_members am
         JOIN pg_roles m ON m.oid = am.member
         WHERE am.roleid = r.oid
       ), '(no members)') AS members,
       (SELECT count(*) FROM pg_auth_members am WHERE am.roleid = r.oid) AS member_count
FROM pg_roles r
WHERE r.rolname NOT LIKE 'pg\_%' ESCAPE '\'
  AND NOT r.rolcanlogin
ORDER BY 1;

## postgres roles-table-grants
SELECT grantee, table_schema, table_name, privilege_type, is_grantable
FROM information_schema.role_table_grants
WHERE grantee NOT IN ('PUBLIC')
ORDER BY grantee, table_schema, table_name, privilege_type
LIMIT 2000;

## postgres roles-flags
SELECT rolname, rolsuper, rolinherit, rolcreaterole, rolcreatedb,
       rolcanlogin, rolreplication, rolconnlimit
FROM pg_roles
WHERE rolname NOT LIKE 'pg\_%' ESCAPE '\'
ORDER BY 1;

## postgres health-locks
SELECT l.locktype, l.mode, l.granted, l.pid, a.usename, a.datname,
  c.relname AS relation, left(a.query, 100) AS query
FROM pg_locks l
LEFT JOIN pg_stat_activity a ON a.pid = l.pid
LEFT JOIN pg_class c ON c.oid = l.relation
WHERE l.pid IS DISTINCT FROM pg_backend_pid()
ORDER BY l.granted, l.pid;

## postgres health-overview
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

## postgres health-activity
SELECT
  CASE WHEN a.backend_type = 'client backend' THEN 'client' ELSE 'worker' END AS class,
  a.pid,
  coalesce(a.usename, '—') AS usename,
  coalesce(a.datname, '—') AS datname,
  coalesce(nullif(a.application_name, ''), '—') AS app,
  a.backend_type,
  coalesce(a.state, '—') AS state,
  coalesce(a.wait_event, a.wait_event_type, '—') AS wait,
  left(coalesce(a.query, ''), 120) AS query
FROM pg_stat_activity a
WHERE a.pid <> pg_backend_pid()
  AND (
    a.backend_type = 'client backend'
    OR a.state = 'active'
    OR coalesce(a.wait_event_type, '') <> 'Activity'
  )
ORDER BY
  CASE WHEN a.backend_type = 'client backend' THEN 0 ELSE 1 END,
  CASE a.state
    WHEN 'active' THEN 0
    WHEN 'idle in transaction' THEN 1
    WHEN 'idle in transaction (aborted)' THEN 1
    WHEN 'idle' THEN 2
    ELSE 3
  END,
  a.query_start DESC NULLS LAST;

## postgres health-blocking
SELECT blocked.pid AS blocked_pid,
  blocked.usename AS blocked_user,
  blocking.pid AS blocking_pid,
  blocking.usename AS blocking_user,
  blocked.wait_event_type,
  blocked.wait_event,
  left(blocked.query, 120) AS blocked_query,
  left(blocking.query, 120) AS blocking_query
FROM pg_stat_activity blocked
JOIN pg_locks bl ON bl.pid = blocked.pid AND NOT bl.granted
JOIN pg_locks kl ON kl.locktype = bl.locktype
  AND kl.database IS NOT DISTINCT FROM bl.database
  AND kl.relation IS NOT DISTINCT FROM bl.relation
  AND kl.page IS NOT DISTINCT FROM bl.page
  AND kl.tuple IS NOT DISTINCT FROM bl.tuple
  AND kl.virtualxid IS NOT DISTINCT FROM bl.virtualxid
  AND kl.transactionid IS NOT DISTINCT FROM bl.transactionid
  AND kl.classid IS NOT DISTINCT FROM bl.classid
  AND kl.objid IS NOT DISTINCT FROM bl.objid
  AND kl.objsubid IS NOT DISTINCT FROM bl.objsubid
  AND kl.pid <> bl.pid
  AND kl.granted
JOIN pg_stat_activity blocking ON blocking.pid = kl.pid
ORDER BY blocked.pid;

## postgres health-waits
SELECT coalesce(wait_event_type, '(none)') AS wait_event_type,
  coalesce(wait_event, '(none)') AS wait_event,
  count(*) AS backends,
  count(*) FILTER (WHERE state = 'active') AS active
FROM pg_stat_activity
WHERE pid <> pg_backend_pid()
GROUP BY 1, 2
ORDER BY backends DESC
LIMIT 40;

## postgres health-bloat
SELECT n.nspname AS schema,
  c.relname AS relation,
  pg_size_pretty(pg_total_relation_size(c.oid)) AS total_size,
  pg_size_pretty(pg_relation_size(c.oid)) AS table_size,
  c.reltuples::bigint AS est_rows
FROM pg_class c
JOIN pg_namespace n ON n.oid = c.relnamespace
WHERE c.relkind = 'r'
  AND n.nspname NOT IN ('pg_catalog', 'information_schema')
ORDER BY pg_total_relation_size(c.oid) DESC
LIMIT 500;

## postgres health-indexes
SELECT schemaname, relname AS table, indexrelname AS index,
  idx_scan, idx_tup_read, idx_tup_fetch,
  pg_size_pretty(pg_relation_size(indexrelid)) AS index_size
FROM pg_stat_user_indexes
ORDER BY idx_scan ASC, pg_relation_size(indexrelid) DESC
LIMIT 500;

## mysql health-overview
SELECT VARIABLE_NAME AS metric, VARIABLE_VALUE AS value
FROM performance_schema.global_status
WHERE VARIABLE_NAME IN (
  'Threads_connected','Threads_running','Uptime','Questions','Slow_queries'
)
UNION ALL
SELECT VARIABLE_NAME, VARIABLE_VALUE
FROM performance_schema.global_variables
WHERE VARIABLE_NAME = 'max_connections'
ORDER BY metric;

## mysql health-activity
SELECT id, user, host, db, command, time,
  coalesce(state, '—') AS state,
  left(coalesce(info, ''), 120) AS query
FROM information_schema.processlist
ORDER BY
  CASE WHEN command = 'Sleep' THEN 1 ELSE 0 END,
  time DESC
LIMIT 500;

## mysql health-locks
SELECT id AS session_id, user, host, db, command, time, state,
  left(info, 160) AS query
FROM information_schema.processlist
WHERE (state IS NOT NULL AND (
  state LIKE '%lock%' OR state LIKE '%Lock%' OR state LIKE 'Waiting%'
)) OR (command <> 'Sleep' AND info IS NOT NULL AND time > 5)
ORDER BY time DESC
LIMIT 100;

## mysql health-innodb
SELECT VARIABLE_NAME AS metric, VARIABLE_VALUE AS value
FROM performance_schema.global_status
WHERE VARIABLE_NAME IN (
  'Innodb_buffer_pool_read_requests','Innodb_buffer_pool_reads',
  'Innodb_buffer_pool_pages_dirty','Innodb_row_lock_current_waits',
  'Innodb_row_lock_time','Innodb_rows_read','Innodb_rows_inserted',
  'Innodb_rows_updated','Innodb_rows_deleted'
)
ORDER BY VARIABLE_NAME;

## mysql health-expensive
SELECT id AS session_id, user, host, db, time AS sec,
  left(info, 200) AS query
FROM information_schema.processlist
WHERE command <> 'Sleep' AND info IS NOT NULL
ORDER BY time DESC
LIMIT 200;

## clickhouse health-overview
SELECT 'processes' AS metric, toString(count()) AS value FROM system.processes
UNION ALL
SELECT 'merges', toString(count()) FROM system.merges
UNION ALL
SELECT 'mutations', toString(count()) FROM system.mutations WHERE is_done = 0
UNION ALL
SELECT 'databases', toString(count()) FROM system.databases
WHERE name NOT IN ('system','INFORMATION_SCHEMA','information_schema')

## clickhouse health-activity
SELECT query_id, user, elapsed, read_rows, written_rows, memory_usage,
  left(query, 160) AS query
FROM system.processes
ORDER BY elapsed DESC

## clickhouse health-merges
SELECT database, table, elapsed, progress, num_parts, is_mutation,
  total_size_bytes_compressed, bytes_read_uncompressed
FROM system.merges
ORDER BY elapsed DESC
LIMIT 50

## clickhouse health-parts
SELECT database, table, count() AS parts,
  sum(rows) AS rows,
  formatReadableSize(sum(bytes_on_disk)) AS on_disk
FROM system.parts
WHERE active
GROUP BY database, table
ORDER BY sum(bytes_on_disk) DESC
LIMIT 500

## sqlite overview
SELECT 'page_count' AS metric, (SELECT page_count FROM pragma_page_count()) AS value UNION ALL SELECT 'page_size', (SELECT page_size FROM pragma_page_size()) UNION ALL SELECT 'freelist_pages', (SELECT freelist_count FROM pragma_freelist_count()) UNION ALL SELECT 'journal_mode', (SELECT journal_mode FROM pragma_journal_mode()) UNION ALL SELECT 'encoding', (SELECT encoding FROM pragma_encoding()) UNION ALL SELECT 'tables', (SELECT count(*) FROM sqlite_master WHERE type = 'table') UNION ALL SELECT 'indexes', (SELECT count(*) FROM sqlite_master WHERE type = 'index');
## sqlite integrity
SELECT * FROM pragma_integrity_check();
## sqlite foreign-keys
SELECT * FROM pragma_foreign_key_check();
## sqlite indexes
SELECT m.name AS tbl, il.name AS idx, il."unique" AS is_unique, il.origin FROM sqlite_master m, pragma_index_list(m.name) il WHERE m.type = 'table' ORDER BY 1, 2;
## sqlite tables
SELECT name, type FROM sqlite_master WHERE name NOT LIKE 'sqlite_%' ORDER BY type, name;

## mssql health-overview
SELECT 'version' AS metric, CAST(SERVERPROPERTY('ProductVersion') AS nvarchar(40)) AS value
UNION ALL SELECT 'edition', CAST(SERVERPROPERTY('Edition') AS nvarchar(80))
UNION ALL SELECT 'sessions (user)', CAST(COUNT(*) AS nvarchar(20)) FROM sys.dm_exec_sessions WHERE is_user_process = 1
UNION ALL SELECT 'requests running', CAST(COUNT(*) AS nvarchar(20)) FROM sys.dm_exec_requests WHERE session_id > 50
UNION ALL SELECT 'uptime (min)', CAST(DATEDIFF(minute, sqlserver_start_time, SYSDATETIME()) AS nvarchar(20)) FROM sys.dm_os_sys_info
UNION ALL SELECT 'memory used (MB)', CAST(physical_memory_in_use_kb / 1024 AS nvarchar(20)) FROM sys.dm_os_process_memory
UNION ALL SELECT 'databases', CAST(COUNT(*) AS nvarchar(20)) FROM sys.databases;

## mssql health-activity
SELECT s.session_id, s.login_name, s.host_name, DB_NAME(r.database_id) AS db, r.status, r.command,
  r.wait_type, r.total_elapsed_time AS ms, LEFT(t.text, 160) AS query
FROM sys.dm_exec_sessions s
LEFT JOIN sys.dm_exec_requests r ON r.session_id = s.session_id
OUTER APPLY sys.dm_exec_sql_text(r.sql_handle) t
WHERE s.is_user_process = 1
ORDER BY r.total_elapsed_time DESC;

## mssql health-blocking
SELECT r.session_id, r.blocking_session_id AS blocked_by, r.wait_type, r.wait_time AS wait_ms,
  DB_NAME(r.database_id) AS db, LEFT(t.text, 160) AS query
FROM sys.dm_exec_requests r
OUTER APPLY sys.dm_exec_sql_text(r.sql_handle) t
WHERE r.blocking_session_id <> 0
ORDER BY r.wait_time DESC;

## mssql health-locks
SELECT request_session_id AS session_id, resource_type, DB_NAME(resource_database_id) AS db,
  request_mode, request_status, resource_description
FROM sys.dm_tran_locks
WHERE request_session_id > 50
ORDER BY request_status DESC, request_session_id;

## mssql health-waits
SELECT TOP 30 wait_type, waiting_tasks_count AS waits, wait_time_ms, signal_wait_time_ms
FROM sys.dm_os_wait_stats
WHERE wait_type NOT LIKE '%SLEEP%' AND wait_type NOT LIKE 'BROKER%' AND wait_type NOT IN ('LAZYWRITER_SLEEP','XE_TIMER_EVENT','XE_DISPATCHER_WAIT','REQUEST_FOR_DEADLOCK_SEARCH','CHECKPOINT_QUEUE','SQLTRACE_BUFFER_FLUSH','DIRTY_PAGE_POLL','HADR_FILESTREAM_IOMGR_IOCOMPLETION')
  AND wait_time_ms > 0
ORDER BY wait_time_ms DESC;

## mssql health-expensive
SELECT TOP 30 qs.execution_count AS calls, qs.total_elapsed_time / 1000 AS total_ms,
  qs.total_elapsed_time / qs.execution_count / 1000 AS avg_ms, qs.total_logical_reads AS reads,
  LEFT(t.text, 200) AS query
FROM sys.dm_exec_query_stats qs
CROSS APPLY sys.dm_exec_sql_text(qs.sql_handle) t
ORDER BY qs.total_elapsed_time DESC;

## mssql health-indexes
SELECT TOP 100 OBJECT_SCHEMA_NAME(i.object_id) AS schema_name, OBJECT_NAME(i.object_id) AS table_name, i.name AS index_name,
  ISNULL(u.user_seeks, 0) AS seeks, ISNULL(u.user_scans, 0) AS scans, ISNULL(u.user_lookups, 0) AS lookups, ISNULL(u.user_updates, 0) AS updates
FROM sys.indexes i
LEFT JOIN sys.dm_db_index_usage_stats u ON u.object_id = i.object_id AND u.index_id = i.index_id AND u.database_id = DB_ID()
WHERE OBJECTPROPERTY(i.object_id, 'IsUserTable') = 1 AND i.name IS NOT NULL
ORDER BY ISNULL(u.user_seeks, 0) + ISNULL(u.user_scans, 0) + ISNULL(u.user_lookups, 0), ISNULL(u.user_updates, 0) DESC;

## mssql database-sizes
SELECT DB_NAME(database_id) AS db, type_desc AS kind, name AS file_name, size * 8 / 1024 AS size_mb, physical_name
FROM sys.master_files
ORDER BY DB_NAME(database_id), type_desc;

## mssql backup-history
SELECT TOP 100 database_name, type AS kind, backup_start_date, backup_finish_date, backup_size / 1048576 AS size_mb, user_name
FROM msdb.dbo.backupset
ORDER BY backup_finish_date DESC;

## mssql roles-logins
SELECT name, type_desc, is_disabled, default_database_name, create_date
FROM sys.server_principals
WHERE type IN ('S', 'U', 'G') AND name NOT LIKE '##%'
ORDER BY name;

## mssql roles-memberships
SELECT r.name AS role_name, m.name AS member_name
FROM sys.database_role_members rm
JOIN sys.database_principals r ON r.principal_id = rm.role_principal_id
JOIN sys.database_principals m ON m.principal_id = rm.member_principal_id
ORDER BY 1, 2;
