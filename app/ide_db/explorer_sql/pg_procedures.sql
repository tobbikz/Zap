SELECT p.proname FROM pg_proc p
JOIN pg_namespace n ON n.oid = p.pronamespace
WHERE n.nspname = '{schema}' AND p.prokind = 'p'
ORDER BY 1
