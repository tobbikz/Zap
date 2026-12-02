SELECT slot_name, plugin, slot_type, active, restart_lsn, confirmed_flush_lsn
 FROM pg_replication_slots ORDER BY 1;
