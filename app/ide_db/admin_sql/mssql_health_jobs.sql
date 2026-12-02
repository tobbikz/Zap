SELECT j.name AS job_name, j.enabled,
  CASE jh.run_status
    WHEN 0 THEN 'Failed' WHEN 1 THEN 'Succeeded' WHEN 2 THEN 'Retry'
    WHEN 3 THEN 'Canceled' WHEN 4 THEN 'In progress'
    ELSE CAST(jh.run_status AS nvarchar(16))
  END AS last_run_status,
  msdb.dbo.agent_datetime(jh.run_date, jh.run_time) AS last_run_at,
  jh.run_duration AS last_run_duration
FROM msdb.dbo.sysjobs j
OUTER APPLY (
  SELECT TOP 1 * FROM msdb.dbo.sysjobhistory h
  WHERE h.job_id = j.job_id AND h.step_id = 0 ORDER BY h.instance_id DESC
) jh
ORDER BY j.name;
