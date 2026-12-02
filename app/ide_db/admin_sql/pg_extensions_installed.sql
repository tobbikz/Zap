SELECT e.extname AS name,
       e.extversion AS version,
       n.nspname AS schema,
       coalesce(d.description, '') AS description
FROM pg_extension e
JOIN pg_namespace n ON n.oid = e.extnamespace
LEFT JOIN pg_description d
  ON d.objoid = e.oid AND d.classoid = 'pg_extension'::regclass
ORDER BY 1;
