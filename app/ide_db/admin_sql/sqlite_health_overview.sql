SELECT 'version' AS metric, sqlite_version() AS value
UNION ALL SELECT 'database', 'main'
UNION ALL SELECT 'page_count', CAST((SELECT page_count FROM pragma_page_count()) AS TEXT)
UNION ALL SELECT 'page_size', CAST((SELECT page_size FROM pragma_page_size()) AS TEXT);
