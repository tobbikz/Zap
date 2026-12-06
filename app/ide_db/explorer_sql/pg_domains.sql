SELECT t.typname FROM pg_type t
JOIN pg_namespace n ON n.oid = t.typnamespace
WHERE n.nspname = '{schema}' AND t.typtype = 'd'
ORDER BY 1
