SELECT con.conname || '|' || pg_get_constraintdef(con.oid)
FROM pg_constraint con
JOIN pg_namespace n ON n.oid = con.connamespace
WHERE n.nspname = '{schema}' AND con.contype = 'c' ORDER BY 1
