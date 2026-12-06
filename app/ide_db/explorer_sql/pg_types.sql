SELECT t.typname FROM pg_type t
JOIN pg_namespace n ON n.oid = t.typnamespace
WHERE n.nspname = '{schema}'
  AND t.typtype IN ('c','e','r')
  AND NOT EXISTS (
    SELECT 1 FROM pg_class c WHERE c.reltype = t.oid AND c.relkind = 'c'
  )
ORDER BY 1
