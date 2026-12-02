SELECT name, default_version, coalesce(comment, '') AS comment
FROM pg_available_extensions
WHERE installed_version IS NULL
ORDER BY 1;
