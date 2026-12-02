SELECT d.datname, pg_catalog.pg_get_userbyid(d.datdba) AS owner,
 pg_catalog.pg_encoding_to_char(d.encoding) AS encoding,
 pg_catalog.pg_size_pretty(pg_catalog.pg_database_size(d.datname)) AS size
 FROM pg_catalog.pg_database d
 WHERE d.datistemplate = false
 ORDER BY 1;
