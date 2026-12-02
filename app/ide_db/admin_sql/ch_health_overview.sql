SELECT 'processes' AS metric, toString(count()) AS value FROM system.processes
UNION ALL SELECT 'merges', toString(count()) FROM system.merges
UNION ALL SELECT 'mutations', toString(count()) FROM system.mutations WHERE is_done = 0
UNION ALL SELECT 'databases', toString(count()) FROM system.databases
WHERE name NOT IN ('system','INFORMATION_SCHEMA','information_schema');
