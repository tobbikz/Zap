SHOW GLOBAL STATUS WHERE Variable_name IN (
  'Threads_connected','Threads_running','Questions','Uptime','Slow_queries',
  'Innodb_buffer_pool_read_requests','Innodb_buffer_pool_reads'
);
