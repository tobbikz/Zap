SELECT DB_NAME(database_id) AS db_name,
  CAST(SUM(size) * 8.0 / 1024 AS decimal(18,1)) AS size_mb
FROM sys.master_files
GROUP BY database_id
ORDER BY size_mb DESC;
