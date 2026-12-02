SELECT r.rolname AS role_name,
       CASE WHEN r.rolcanlogin THEN 'login' ELSE 'group' END AS kind,
       COALESCE((
         SELECT string_agg(
           CASE WHEN m.rolcanlogin THEN m.rolname || ' (user)' ELSE m.rolname END,
           ', ' ORDER BY m.rolname)
         FROM pg_auth_members am
         JOIN pg_roles m ON m.oid = am.member
         WHERE am.roleid = r.oid
       ), '(no members)') AS members,
       (SELECT count(*) FROM pg_auth_members am WHERE am.roleid = r.oid) AS member_count
FROM pg_roles r
WHERE r.rolname NOT LIKE 'pg\_%' ESCAPE '\'
  AND NOT r.rolcanlogin
ORDER BY 1;
