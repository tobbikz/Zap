-- Soft status when extension missing (PG errors if FROM names a missing relation).
SELECT
  CASE
    WHEN EXISTS (SELECT 1 FROM pg_extension WHERE extname = 'pg_stat_statements')
      THEN 'pg_stat_statements ready — enable shared_preload_libraries + CREATE EXTENSION, then re-run Top SQL pack with live query'
    ELSE 'pg_stat_statements not installed — CREATE EXTENSION pg_stat_statements; (may need shared_preload_libraries)'
  END AS status,
  (SELECT count(*) FROM pg_extension WHERE extname = 'pg_stat_statements') AS installed;
