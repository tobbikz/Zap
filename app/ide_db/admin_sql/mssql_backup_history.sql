SELECT TOP 40
  bs.database_name,
  CASE bs.type
    WHEN 'D' THEN 'Full'
    WHEN 'I' THEN 'Diff'
    WHEN 'L' THEN 'Log'
    ELSE bs.type
  END AS backup_type,
  bs.backup_start_date,
  bs.backup_finish_date,
  CAST(bs.backup_size / 1024.0 / 1024.0 AS decimal(18,1)) AS size_mb,
  bmf.physical_device_name AS device,
  bs.user_name
FROM msdb.dbo.backupset bs
LEFT JOIN msdb.dbo.backupmediafamily bmf ON bmf.media_set_id = bs.media_set_id
ORDER BY bs.backup_finish_date DESC;
