SELECT database, table, is_leader, absolute_delay, queue_size
FROM system.replicas
ORDER BY absolute_delay DESC
LIMIT 50;
