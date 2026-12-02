SHOW VARIABLES WHERE Variable_name IN (
  'max_connections','version','version_comment','innodb_buffer_pool_size',
  'innodb_log_file_size','character_set_server','collation_server',
  'sql_mode','time_zone','wait_timeout','interactive_timeout'
);
