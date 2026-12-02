SELECT name, setting, unit, short_desc
 FROM pg_settings
 WHERE name IN (
   'max_connections','shared_buffers','work_mem','maintenance_work_mem',
   'effective_cache_size','random_page_cost','checkpoint_completion_target',
   'wal_level','max_wal_size','min_wal_size','synchronous_commit',
   'autovacuum','log_min_duration_statement',
   'wal_buffers','default_statistics_target','listen_addresses'
 )
 ORDER BY name;
