SELECT job_id, creation_time, state, statement_type
 FROM INFORMATION_SCHEMA.JOBS_BY_PROJECT
 ORDER BY creation_time DESC LIMIT 25;
