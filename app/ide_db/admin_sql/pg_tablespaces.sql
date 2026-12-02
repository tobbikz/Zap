SELECT spcname, pg_tablespace_location(oid) AS location,
 pg_size_pretty(pg_tablespace_size(oid)) AS size
 FROM pg_tablespace ORDER BY 1;
