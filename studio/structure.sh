# Table structure / properties / DDL panel text (sourced by lattice.sh: `structure PATH [ddl|props]`).
# Sections follow the Rust structure pane: STATS, COLUMNS, INDEXES, FOREIGN KEYS, TRIGGERS, ROUTINES, GRANTS, DDL.
# Uses the helpers of lattice.sh: sqlj, sq, tparts, cat_columns.

sec() { printf '\n%s\n' "$1"; }
# rows of a query -> lines through a jq expression ("  (none)" when empty)
rows() { # rows SQL JQEXPR
  o=$(sqlj "$1" | jq -r --arg tb "$TB" "(.result.result // [])[]? | $2" 2>/dev/null)
  if [ -n "$o" ]; then printf '%s\n' "$o"; else echo "  (none)"; fi
}
sec_rows() { sec "$1"; rows "$2" "$3"; }

struct_sqlite() {
  t=$(sq "$TB")
  sec STATS
  sqlj "SELECT count(*) AS n FROM \"$TB\"" | jq -r '.result.result[0] | "  rows        \(.n)"'
  sec "COLUMNS"
  rows "SELECT name, type, \"notnull\" AS nn, dflt_value AS d, pk FROM pragma_table_info('$t')" '"  \(.name)  \(.type)\(if .nn == 1 then "  NOT NULL" else "" end)\(if (.d // "") != "" then "  DEFAULT \(.d)" else "" end)\(if .pk > 0 then "  PK" else "" end)"'
  sec_rows "INDEXES" "SELECT l.name AS name, l.\"unique\" AS u, (SELECT group_concat(i.name, ', ') FROM pragma_index_info(l.name) i) AS cols FROM pragma_index_list('$t') l" '"  \(if .u == 1 then "UNIQUE " else "" end)\(.name) (\(.cols))"'
  sec_rows "FOREIGN KEYS" "SELECT \"from\" AS c, \"table\" AS rt, \"to\" AS rc FROM pragma_foreign_key_list('$t')" '"  \(.c) -> \(.rt)(\(.rc))"'
  sec_rows "TRIGGERS" "SELECT name FROM sqlite_master WHERE type = 'trigger' AND tbl_name = '$t'" '"  \(.name)"'
  sec "ROUTINES"; echo "  (sqlite has none)"
  sec "GRANTS"; echo "  -- sqlite has no privileges"
  sec DDL
  sqlj "SELECT sql FROM sqlite_master WHERE tbl_name = '$t' AND sql IS NOT NULL ORDER BY CASE type WHEN 'table' THEN 0 ELSE 1 END" | jq -r '.result.result[]? | .sql + ";"'
}

struct_postgres() {
  s=$(sq "${SC:-public}"); t=$(sq "$TB")
  sec STATS
  sqlj "SELECT c.reltuples::bigint AS est, pg_size_pretty(pg_total_relation_size(c.oid)) AS total, pg_size_pretty(pg_relation_size(c.oid)) AS tbl FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace WHERE n.nspname = '$s' AND c.relname = '$t'" | jq -r '.result.result[0]? | "  rows (est)  \(.est)\(if (.est | tonumber) < 0 then " (not analyzed)" else "" end)\n  total size  \(.total)\n  table size  \(.tbl)"'
  sec "COLUMNS"
  rows "SELECT column_name AS c, data_type AS t, is_nullable AS n, column_default AS d FROM information_schema.columns WHERE table_schema = '$s' AND table_name = '$t' ORDER BY ordinal_position" '"  \(.c)  \(.t)\(if .n == "NO" then "  NOT NULL" else "" end)\(if (.d // "") != "" then "  DEFAULT \(.d)" else "" end)"'
  sec_rows "INDEXES" "SELECT indexname AS n, indexdef AS d FROM pg_indexes WHERE schemaname = '$s' AND tablename = '$t' ORDER BY 1" '"  \(.n)\n      \(.d)"'
  sec_rows "FOREIGN KEYS" "SELECT conname AS n, pg_get_constraintdef(oid) AS d FROM pg_constraint WHERE contype = 'f' AND conrelid = '\"$s\".\"$t\"'::regclass" '"  \(.n)  \(.d)"'
  sec_rows "TRIGGERS" "SELECT trigger_name AS n, event_manipulation AS e, action_timing AS a FROM information_schema.triggers WHERE event_object_schema = '$s' AND event_object_table = '$t'" '"  \(.n)  \(.a) \(.e)"'
  sec_rows "ROUTINES" "SELECT routine_name AS n, routine_type AS k FROM information_schema.routines WHERE routine_schema = '$s' AND routine_name NOT LIKE 'pg\\_%' ORDER BY 1 LIMIT 40" '"  \(.k | ascii_downcase) \(.n)"'
  sec_rows "GRANTS" "SELECT grantee AS g, string_agg(privilege_type, ', ' ORDER BY privilege_type) AS p FROM information_schema.role_table_grants WHERE table_schema = '$s' AND table_name = '$t' GROUP BY grantee ORDER BY 1" '"  GRANT \(.p) ON \($tb) TO \(.g);"'
  sec DDL
  sqlj "SELECT 'CREATE TABLE ' || quote_ident('$s') || '.' || quote_ident('$t') || E' (\n' || (SELECT string_agg('  ' || quote_ident(a.attname) || ' ' || format_type(a.atttypid, a.atttypmod) || CASE WHEN a.attnotnull THEN ' NOT NULL' ELSE '' END || COALESCE(' DEFAULT ' || pg_get_expr(d.adbin, d.adrelid), ''), E',\n' ORDER BY a.attnum) FROM pg_attribute a LEFT JOIN pg_attrdef d ON d.adrelid = a.attrelid AND d.adnum = a.attnum WHERE a.attrelid = '\"$s\".\"$t\"'::regclass AND a.attnum > 0 AND NOT a.attisdropped) || COALESCE(E',\n' || (SELECT string_agg('  CONSTRAINT ' || quote_ident(conname) || ' ' || pg_get_constraintdef(oid), E',\n') FROM pg_constraint WHERE contype <> 'n' AND conrelid = '\"$s\".\"$t\"'::regclass), '') || E'\n);' AS ddl" | jq -r '.result.result[0].ddl // "-- DDL unavailable"'
  sqlj "SELECT indexdef || ';' AS d FROM pg_indexes WHERE schemaname = '$s' AND tablename = '$t' AND indexname NOT IN (SELECT conname FROM pg_constraint WHERE conrelid = '\"$s\".\"$t\"'::regclass) ORDER BY 1" | jq -r '.result.result[]?.d'
}

struct_mysql() {
  s=$(sq "${SC:-$CD}"); t=$(sq "$TB")
  sec STATS
  sqlj "SELECT table_rows AS r, data_length AS d, index_length AS i, engine AS e FROM information_schema.tables WHERE table_schema = '$s' AND table_name = '$t'" | jq -r '.result.result[0]? | "  rows (est)  \(.r // .TABLE_ROWS)\n  data bytes  \(.d // .DATA_LENGTH)\n  index bytes \(.i // .INDEX_LENGTH)\n  engine      \(.e // .ENGINE)"'
  sec "COLUMNS"
  rows "SELECT column_name AS c, column_type AS t, is_nullable AS n, column_default AS d, column_key AS k, extra AS x FROM information_schema.columns WHERE table_schema = '$s' AND table_name = '$t' ORDER BY ordinal_position" '"  \((.c // .COLUMN_NAME))  \((.t // .COLUMN_TYPE))\(if (.n // .IS_NULLABLE) == "NO" then "  NOT NULL" else "" end)\(if (.d // .COLUMN_DEFAULT // "") != "" then "  DEFAULT \(.d // .COLUMN_DEFAULT)" else "" end)\(if (.k // .COLUMN_KEY) == "PRI" then "  PK" else "" end)\(if ((.x // .EXTRA) // "") != "" then "  \(.x // .EXTRA)" else "" end)"'
  sec_rows "INDEXES" "SELECT index_name AS n, non_unique AS u, group_concat(column_name ORDER BY seq_in_index) AS cols FROM information_schema.statistics WHERE table_schema = '$s' AND table_name = '$t' GROUP BY index_name, non_unique ORDER BY 1" '"  \(if (.u // .NON_UNIQUE) == 0 then "UNIQUE " else "" end)\(.n // .INDEX_NAME) (\(.cols // .COLS))"'
  sec_rows "FOREIGN KEYS" "SELECT column_name AS c, referenced_table_name AS rt, referenced_column_name AS rc FROM information_schema.key_column_usage WHERE table_schema = '$s' AND table_name = '$t' AND referenced_table_name IS NOT NULL" '"  \(.c // .COLUMN_NAME) -> \(.rt // .REFERENCED_TABLE_NAME)(\(.rc // .REFERENCED_COLUMN_NAME))"'
  sec_rows "TRIGGERS" "SELECT trigger_name AS n, action_timing AS a, event_manipulation AS e FROM information_schema.triggers WHERE event_object_schema = '$s' AND event_object_table = '$t'" '"  \(.n // .TRIGGER_NAME)  \(.a // .ACTION_TIMING) \(.e // .EVENT_MANIPULATION)"'
  sec_rows "ROUTINES" "SELECT routine_name AS n, routine_type AS k FROM information_schema.routines WHERE routine_schema = '$s' ORDER BY 1 LIMIT 40" '"  \((.k // .ROUTINE_TYPE) | ascii_downcase) \(.n // .ROUTINE_NAME)"'
  sec_rows "GRANTS" "SELECT grantee AS g, privilege_type AS p FROM information_schema.table_privileges WHERE table_schema = '$s' AND table_name = '$t' ORDER BY 1,2" '"  GRANT \(.p // .PRIVILEGE_TYPE) ON \($tb) TO \(.g // .GRANTEE);"'
  sec DDL
  sqlj "SHOW CREATE TABLE \`$s\`.\`$t\`" | jq -r '.result.result[0] | to_entries | map(select(.key | test("Create"))) | .[0].value // "-- DDL unavailable"'
}

struct_clickhouse() {
  s=$(sq "${SC:-$CD}"); t=$(sq "$TB")
  sec STATS
  sqlj "SELECT total_rows AS r, total_bytes AS b, engine AS e FROM system.tables WHERE database = '$s' AND name = '$t'" | jq -r '.result.result[0]? | "  rows        \(.r)\n  bytes       \(.b)\n  engine      \(.e)"'
  sec "COLUMNS"
  rows "SELECT name AS c, type AS t, default_kind AS dk, default_expression AS d, is_in_primary_key AS pk FROM system.columns WHERE database = '$s' AND table = '$t' ORDER BY position" '"  \(.c)  \(.t)\(if .d != "" then "  \(.dk) \(.d)" else "" end)\(if .pk == 1 then "  PK" else "" end)"'
  sec_rows "INDEXES" "SELECT name AS n, expr AS e, type AS t FROM system.data_skipping_indices WHERE database = '$s' AND table = '$t'" '"  \(.n) \(.t) (\(.e))"'
  sec "FOREIGN KEYS"; echo "  (clickhouse has none)"
  sec "TRIGGERS"; echo "  (none)"
  sec "ROUTINES"; echo "  (see SELECT name FROM system.functions WHERE origin = 'SQLUserDefined')"
  sec "GRANTS"; echo "  -- see SHOW GRANTS"
  sec DDL
  sqlj "SHOW CREATE TABLE \`$s\`.\`$t\`" | jq -r '.result.result[0] | to_entries | .[0].value // "-- DDL unavailable"'
}

struct_duckdb() {
  s=$(sq "${SC:-main}"); t=$(sq "$TB")
  sec STATS
  sqlj "SELECT estimated_size AS r, column_count AS c FROM duckdb_tables() WHERE schema_name = '$s' AND table_name = '$t'" | jq -r '.result.result[0]? | "  rows (est)  \(.r)\n  columns     \(.c)"'
  sec "COLUMNS"
  rows "SELECT column_name AS c, data_type AS t, is_nullable AS n, column_default AS d FROM information_schema.columns WHERE table_schema = '$s' AND table_name = '$t' ORDER BY ordinal_position" '"  \(.c)  \(.t)\(if .n == "NO" then "  NOT NULL" else "" end)\(if (.d // "") != "" then "  DEFAULT \(.d)" else "" end)"'
  sec_rows "INDEXES" "SELECT index_name AS n, sql AS s FROM duckdb_indexes() WHERE schema_name = '$s' AND table_name = '$t'" '"  \(.n)\n      \(.s)"'
  sec_rows "FOREIGN KEYS" "SELECT constraint_type AS k, constraint_column_names::VARCHAR AS c FROM duckdb_constraints() WHERE schema_name = '$s' AND table_name = '$t' AND constraint_type = 'FOREIGN KEY'" '"  \(.k) \(.c)"'
  sec "TRIGGERS"; echo "  (duckdb has none)"
  sec "ROUTINES"; echo "  (none)"
  sec "GRANTS"; echo "  -- duckdb has no privileges"
  sec DDL
  sqlj "SELECT sql FROM duckdb_tables() WHERE schema_name = '$s' AND table_name = '$t'" | jq -r '.result.result[0].sql // "-- DDL unavailable"'
}

struct_mssql() {
  d=$(sq "${DBN:-$CD}"); s=$(sq "${SC:-dbo}"); t=$(sq "$TB")
  dq="[$d]."; oid="OBJECT_ID(N'[$d].[$s].[$t]')"
  sec STATS
  sqlj "SELECT SUM(CASE WHEN index_id IN (0,1) THEN row_count ELSE 0 END) AS r, SUM(reserved_page_count) * 8 AS kb FROM ${dq}sys.dm_db_partition_stats WHERE object_id = $oid" | jq -r '.result.result[0]? | "  rows        \(.r)\n  reserved KB \(.kb)"'
  sec "COLUMNS"
  rows "SELECT c.name AS c, ty.name AS t, c.max_length AS ml, c.precision AS p, c.scale AS sc, c.is_nullable AS n, c.is_identity AS idn, ISNULL(dc.definition, '') AS d, ISNULL((SELECT 1 FROM ${dq}sys.index_columns ic JOIN ${dq}sys.indexes i ON i.object_id = ic.object_id AND i.index_id = ic.index_id WHERE i.is_primary_key = 1 AND ic.object_id = c.object_id AND ic.column_id = c.column_id), 0) AS pk FROM ${dq}sys.columns c JOIN ${dq}sys.types ty ON ty.user_type_id = c.user_type_id LEFT JOIN ${dq}sys.default_constraints dc ON dc.parent_object_id = c.object_id AND dc.parent_column_id = c.column_id WHERE c.object_id = $oid ORDER BY c.column_id" '"  \(.c)  \(.t)\(if (.t | test("char|binary")) then "(\(if .ml == -1 then "max" elif (.t | test("^n")) then (.ml / 2 | floor) else .ml end))" elif (.t | test("^(decimal|numeric)$")) then "(\(.p),\(.sc))" else "" end)\(if .n == 0 then "  NOT NULL" else "" end)\(if .idn == 1 then "  IDENTITY" else "" end)\(if (.d // "") != "" then "  DEFAULT \(.d)" else "" end)\(if .pk == 1 then "  PK" else "" end)"'
  sec_rows "INDEXES" "SELECT i.name AS n, i.is_unique AS u, i.is_primary_key AS pk, i.type_desc AS ty, STUFF((SELECT ', ' + c.name FROM ${dq}sys.index_columns ic JOIN ${dq}sys.columns c ON c.object_id = ic.object_id AND c.column_id = ic.column_id WHERE ic.object_id = i.object_id AND ic.index_id = i.index_id AND ic.is_included_column = 0 ORDER BY ic.key_ordinal FOR XML PATH('')), 1, 2, '') AS cols FROM ${dq}sys.indexes i WHERE i.object_id = $oid AND i.name IS NOT NULL ORDER BY i.index_id" '"  \(if .pk == 1 then "PRIMARY KEY " elif .u == 1 then "UNIQUE " else "" end)\(.n) \(.ty) (\(.cols))"'
  sec_rows "FOREIGN KEYS" "SELECT f.name AS n, pc.name AS c, OBJECT_NAME(f.referenced_object_id, DB_ID(N'$d')) AS rt, rc.name AS rc FROM ${dq}sys.foreign_keys f JOIN ${dq}sys.foreign_key_columns k ON k.constraint_object_id = f.object_id JOIN ${dq}sys.columns pc ON pc.object_id = k.parent_object_id AND pc.column_id = k.parent_column_id JOIN ${dq}sys.columns rc ON rc.object_id = k.referenced_object_id AND rc.column_id = k.referenced_column_id WHERE f.parent_object_id = $oid" '"  \(.c) -> \(.rt)(\(.rc))  [\(.n)]"'
  sec_rows "TRIGGERS" "SELECT name AS n, CASE WHEN is_instead_of_trigger = 1 THEN 'INSTEAD OF' ELSE 'AFTER' END AS a FROM ${dq}sys.triggers WHERE parent_id = $oid" '"  \(.n)  \(.a)"'
  sec_rows "ROUTINES" "SELECT TOP 40 name AS n, type_desc AS k FROM ${dq}sys.objects WHERE type IN ('P','FN','IF','TF') AND is_ms_shipped = 0 AND schema_id = SCHEMA_ID(N'$s') ORDER BY 1" '"  \(.k | ascii_downcase) \(.n)"'
  sec_rows "GRANTS" "SELECT pr.name AS g, dp.permission_name AS p, dp.state_desc AS st FROM ${dq}sys.database_permissions dp JOIN ${dq}sys.database_principals pr ON pr.principal_id = dp.grantee_principal_id WHERE dp.major_id = $oid ORDER BY 1,2" '"  \(.st) \(.p) ON \($tb) TO \(.g);"'
  sec DDL
  sqlj "SELECT * FROM (SELECT 0 AS k, 'CREATE TABLE [$s].[$t] (' AS l UNION ALL SELECT c.column_id, '  [' + c.name + '] ' + ty.name + CASE WHEN ty.name LIKE '%char' OR ty.name LIKE '%binary' THEN '(' + CASE WHEN c.max_length = -1 THEN 'max' WHEN ty.name LIKE 'n%' THEN CAST(c.max_length / 2 AS varchar(10)) ELSE CAST(c.max_length AS varchar(10)) END + ')' WHEN ty.name IN ('decimal','numeric') THEN '(' + CAST(c.precision AS varchar(10)) + ',' + CAST(c.scale AS varchar(10)) + ')' WHEN ty.name IN ('datetime2','time','datetimeoffset') THEN '(' + CAST(c.scale AS varchar(10)) + ')' ELSE '' END + CASE WHEN c.is_identity = 1 THEN ' IDENTITY' ELSE '' END + CASE WHEN c.is_nullable = 1 THEN ' NULL' ELSE ' NOT NULL' END + ISNULL(' DEFAULT ' + dc.definition, '') + ',' FROM ${dq}sys.columns c JOIN ${dq}sys.types ty ON ty.user_type_id = c.user_type_id LEFT JOIN ${dq}sys.default_constraints dc ON dc.parent_object_id = c.object_id AND dc.parent_column_id = c.column_id WHERE c.object_id = $oid UNION ALL SELECT 100000, '  PRIMARY KEY (' + STUFF((SELECT ', ' + c2.name FROM ${dq}sys.indexes i2 JOIN ${dq}sys.index_columns ic2 ON ic2.object_id = i2.object_id AND ic2.index_id = i2.index_id JOIN ${dq}sys.columns c2 ON c2.object_id = ic2.object_id AND c2.column_id = ic2.column_id WHERE i2.object_id = $oid AND i2.is_primary_key = 1 ORDER BY ic2.key_ordinal FOR XML PATH('')), 1, 2, '') + '),' WHERE EXISTS (SELECT 1 FROM ${dq}sys.indexes WHERE object_id = $oid AND is_primary_key = 1) UNION ALL SELECT 200000, ');') x ORDER BY k" | jq -r '[.result.result[]?.l] | join("\n") | gsub(",\n\\);"; "\n);")'
}

struct_generic() {
  sec "COLUMNS"
  cat_columns "$1" | awk -F'|' '{ printf "  %s  %s\n", $1, $2 }'
  sec DDL; echo "-- DDL is not available for the $DRV driver"
}

structure_main() {
  tparts "$1"
  conn_prep
  printf '== %s ==\n' "$1"
  case "$DRV" in
    sqlite) struct_sqlite ;;
    postgres) struct_postgres ;;
    mysql) struct_mysql ;;
    clickhouse|chhttp) struct_clickhouse ;;
    duckdb) struct_duckdb ;;
    mssql) struct_mssql ;;
    *) struct_generic "$1" ;;
  esac
}
