SELECT r.rolname AS username,
       CASE WHEN r.rolsuper THEN 'superuser' ELSE 'login' END AS kind,
       COALESCE((
         SELECT string_agg(g.rolname, ', ' ORDER BY g.rolname)
         FROM pg_auth_members am
         JOIN pg_roles g ON g.oid = am.roleid
         WHERE am.member = r.oid
       ), '—') AS member_of,
       r.rolconnlimit AS conn_limit
FROM pg_roles r
WHERE r.rolcanlogin
  AND r.rolname NOT LIKE 'pg\_%' ESCAPE '\'
ORDER BY 1;
