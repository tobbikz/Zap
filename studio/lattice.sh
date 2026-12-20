#!/bin/sh
# OS helper for studio/lattice.lyn (the app logic lives in .lyn).
# `sh_eval` rejects shell metacharacters on purpose, so quoting / pipes / jq live here and
# Lyn only passes plain words and file paths:
#   lattice.sh ping | status
#   lattice.sh exec FILE       run FILE (SQL text; `--` comment lines dropped); line 1 = elapsed ms, rest = JSON
#   lattice.sh order SQL OUT   column order of the SELECT in SQL (aliases, `*` via DESCRIBE) -> JSON array in OUT
#   lattice.sh grid RAW [ORD [CTL]]  JSON line in RAW -> TSV (line 1 = column names, line 2 = n/s types, then rows; NULL for null);
#                              ORD = file written by `order`, CTL (3 lines: sort column, asc|desc, filter text) sorts / filters
#   lattice.sh hist_add FILE | hist_list   query history (ZAP_STUDIO_HIST, default ~/.local/share/zap-studio/history)
#   lattice.sh theme_get | theme_set 0|1   persisted theme (ZAP_STUDIO_CFG, default ~/.config/zap-studio/theme)
#   lattice.sh pretty FILE     pretty-print the JSON line in FILE (raw text when it is not JSON)
#   lattice.sh conn_list | conn_get NAME | conn_save FILE | conn_del NAME | conn_use NAME|- | conn_active | driver
#                              saved connections (ZAP_STUDIO_CONNS, default ~/.config/zap-studio/connections, 0600) and the active one
#                              (ZAP_STUDIO_ACTIVE); drivers: lattice (default) | sqlite | postgres | mysql | clickhouse | duckdb via their CLIs
#   lattice.sh dbs | schemas DB | tables DB.SCHEMA | columns DB.SCHEMA.TABLE     -> one entry per line
set -u
# duckdb switches to an agent-oriented output when it sees an agent env var; Studio needs plain JSON
unset CURSOR_AGENT
HOST="${LAT_HOST:-127.0.0.1}"
PORT="${LAT_PORT:-17540}"
CLIENT="${LAT_INTENT_CLIENT:-$HOME/Projects/Lyn-DB/tools/intent_tcp_client.py}"
[ -f "$CLIENT" ] || CLIENT="$HOME/Proyectos/Lyn-DB/tools/intent_tcp_client.py"

intent() { python3 "$CLIENT" --host "$HOST" --port "$PORT" "$@" 2>&1; }
now() { date +%s%N; }

# ---- saved connections + driver layer ---------------------------------------------------------------
# record: name|driver|host|port|database|user|password|file|opts   (password never leaves this script)
# opts: `tls=MODE;role=viewer|editor|admin;ssh=[ssh options] user@host` (all optional, ';' separated)
CONNS="${ZAP_STUDIO_CONNS:-$HOME/.config/zap-studio/connections}"
ACTIVE="${ZAP_STUDIO_ACTIVE:-$HOME/.config/zap-studio/active}"
DRV=lattice; CH=""; CP=""; CD=""; CU=""; CW=""; CF=""
load_active() {
  an=""
  [ -f "$ACTIVE" ] && an=$(head -1 "$ACTIVE")
  [ -n "$an" ] && [ -f "$CONNS" ] || return 0
  rec=$(awk -F'|' -v n="$an" '$1 == n { print; exit }' "$CONNS")
  apply_rec "$rec"
}
OPTS=""; TLS=""; ROLE=""; SSH=""; SRH=""; SRP=""; MYSSL=""; CHSEC=""
opt() { printf '%s' "$OPTS" | tr ';' '\n' | sed -n "s/^$1=//p" | head -1; }
apply_rec() {
  rec="$1"
  [ -n "$rec" ] || return 0
  DRV=$(printf '%s' "$rec" | cut -d'|' -f2); CH=$(printf '%s' "$rec" | cut -d'|' -f3); CP=$(printf '%s' "$rec" | cut -d'|' -f4)
  CD=$(printf '%s' "$rec" | cut -d'|' -f5); CU=$(printf '%s' "$rec" | cut -d'|' -f6); CW=$(printf '%s' "$rec" | cut -d'|' -f7)
  CF=$(printf '%s' "$rec" | cut -d'|' -f8)
  OPTS=$(printf '%s' "$rec" | cut -d'|' -f9)
  TLS=$(opt tls); ROLE=$(opt role); SSH=$(opt ssh); SRH="$CH"; SRP="$CP"; MYSSL=""; CHSEC=""
  case "$TLS" in
    ""|prefer) ;;
    *) export PGSSLMODE="$TLS"
       case "$TLS" in disable) MYSSL="--ssl-mode=DISABLED" ;; allow) MYSSL="--ssl-mode=PREFERRED" ;; require) MYSSL="--ssl-mode=REQUIRED"; CHSEC="--secure" ;; verify-ca) MYSSL="--ssl-mode=VERIFY_CA"; CHSEC="--secure" ;; verify-full) MYSSL="--ssl-mode=VERIFY_IDENTITY"; CHSEC="--secure" ;; esac ;;
  esac
  if [ "$DRV" = lattice ]; then [ -n "$CH" ] && HOST="$CH"; [ -n "$CP" ] && PORT="$CP"; fi
}
[ "${1:-}" = conn_test ] || load_active
sq() { printf '%s' "$1" | sed "s/'/''/g"; }
wrapj() { jq -c '{ok: true, kind: "zap.sql", result: {ok: "select", result: .}}'; }
# sqlite3 >= 3.4x prints EXPLAIN QUERY PLAN as a text tree even with -json: turn it into id / parent / notused / detail rows
qplanj() {
  awk 'NR == 1 { next } {
    line = $0; d = 0
    while (substr(line, 1, 3) == "|  " || substr(line, 1, 3) == "   ") { line = substr(line, 4); d++ }
    sub(/^(`--|\|--)/, "", line)
    id = NR; par = (d > 0) ? last[d - 1] : 0; last[d] = id
    gsub(/\\/, "\\\\", line); gsub(/"/, "\\\"", line)
    printf "%s{\"id\":%d,\"parent\":%d,\"notused\":0,\"detail\":\"%s\"}", (NR > 2 ? "," : "["), id, par, line
  } END { print "]" }'
}
errj() {
  m=$(printf '%s' "$1" | sed 's/^Parse error in [0-9a-z ]*argument: //; s/^Error: in prepare, //')
  case "$m" in
    *pg_stat_statements*"does not exist"*) m="$m
hint: add pg_stat_statements to shared_preload_libraries, restart postgres, then CREATE EXTENSION pg_stat_statements in this database" ;;
    *performance_schema*|*"Unknown table 'global_status'"*) m="$m
hint: needs MySQL 5.7+/8.x with performance_schema enabled" ;;
  esac
  jq -nc --arg e "$m" '{ok: false, error: $e}'
}
# CSV / TSV (header line first) -> JSON array of objects (numbers inferred, NULL -> null for TSV)
tabj() {
  python3 -c '
import csv, io, json, sys
mode = sys.argv[1]
d = sys.stdin.read()
if not d.strip():
    print("[]"); sys.exit(0)
rd = csv.reader(io.StringIO(d), delimiter="," if mode == "csv" else "\t")
rows = list(rd)
h = rows[0]
def cv(x):
    if mode == "tsv" and x == "NULL": return None
    try: return int(x)
    except Exception: pass
    try: return float(x)
    except Exception: return x
print(json.dumps([{h[i]: cv(r[i]) if i < len(r) else None for i in range(len(h))} for r in rows[1:]]))' "$1"
}
# run SQL on the active connection -> one JSON line shaped like Lattice's zap.sql reply
TXF="${ZAP_STUDIO_TX:-$HOME/.config/zap-studio/tx.active}"
BR="$(dirname "$0")/bridge.py"
bcall() { python3 "$BR" call "$@"; }
# SSH tunnel for this connection: the bridge keeps `ssh -N -L` alive; the driver then talks to 127.0.0.1:LOCAL
conn_prep() {
  [ -n "$SSH" ] || return 0
  case "$DRV" in sqlite|duckdb|lattice) return 0 ;; esac
  rp="$SRP"; [ -n "$rp" ] || case "$DRV" in postgres) rp=5432 ;; mysql) rp=3306 ;; clickhouse) rp=9000 ;; esac
  lp=$(( 20000 + $(printf '%s' "$SRH:$rp:$SSH" | cksum | cut -d' ' -f1) % 20000 ))
  case "$(bcall list 2>/dev/null)" in *"tun_$lp|"*) ;; *) bcall tunnel_open "tun_$lp" "$SSH $lp:${SRH:-127.0.0.1}:$rp" >/dev/null 2>&1 ;; esac
  CH=127.0.0.1; CP=$lp
}
# statement(s) through the persistent manual-transaction session
sqls() {
  f=$(mktemp); printf '%s\n' "$1" > "$f"; o=$(bcall sql_run tx "@$f" 2>&1); rm -f "$f"
  case "$DRV" in
    sqlite) if printf '%s' "$o" | grep -q '^Error\|^error:\|^Parse error'; then errj "$o"; else [ -n "$o" ] || o='[]'; printf '%s' "$o" | jq -c '.' >/dev/null 2>&1 && printf '%s' "$o" | wrapj || errj "$o"; fi ;;
    postgres) if printf '%s' "$o" | grep -q '^ERROR\|^error:'; then errj "$o"; else printf '%s' "$o" | tabj csv | wrapj; fi ;;
    mysql) if printf '%s' "$o" | grep -q '^ERROR\|^error:'; then errj "$o"; else printf '%s' "$o" | tabj tsv | wrapj; fi ;;
  esac
}
sqlj() {
  conn_prep
  [ -f "$TXF" ] && [ "$DRV" != lattice ] && { sqls "$1"; return; }
  case "$DRV" in
    lattice) intent --kind zap.sql --sql "$1" ;;
    sqlite)
      o=$(sqlite3 ${TXN:+-bail} -json "$CF" "$1" 2>&1) && { [ -n "$o" ] || o='[]'; if printf '%s' "$o" | jq -c '.' >/dev/null 2>&1; then printf '%s' "$o" | wrapj; elif printf '%s' "$o" | head -1 | grep -q '^QUERY PLAN'; then printf '%s\n' "$o" | qplanj | wrapj; else errj "$o"; fi; } || errj "$o" ;;
    duckdb)
      o=$(duckdb "$CF" -json -c "$1" 2>&1) && { [ -n "$o" ] || o='[]'; printf '%s' "$o" | wrapj; } || errj "$o" ;;
    postgres)
      o=$(PGPASSWORD="$CW" psql -h "${CH:-127.0.0.1}" -p "${CP:-5432}" -U "${CU:-postgres}" -d "${CD:-postgres}" -X -q --csv -c "$1" 2>&1) && printf '%s' "$o" | tabj csv | wrapj || errj "$o" ;;
    mysql)
      o=$(MYSQL_PWD="$CW" mysql $MYSSL -h "${CH:-127.0.0.1}" -P "${CP:-3306}" -u "${CU:-root}" ${CD:+"$CD"} -B --raw -e "$1" 2>&1) && printf '%s' "$o" | tabj tsv | wrapj || errj "$o" ;;
    clickhouse)
      o=$(clickhouse-client $CHSEC --host "${CH:-127.0.0.1}" --port "${CP:-9000}" --user "${CU:-default}" --password "$CW" ${CD:+-d "$CD"} --output_format_json_quote_64bit_integers=0 --format JSONEachRow -q "$1" 2>&1) && { printf '%s' "$o" | jq -sc '.' | wrapj; } || errj "$o" ;;
    *) errj "unknown driver $DRV" ;;
  esac
}
q() { sqlj "$1"; }
# values of the first column of a catalog query, one per line
col1() { sqlj "$1" | jq -r '.result.result[]? | to_entries[0].value' 2>/dev/null; }
# "name|type" pairs from a catalog query with columns aliased name, type
nty() { sqlj "$1" | jq -r '.result.result[]? | "\(.name)|\(.type // "")"' 2>/dev/null; }
# split a dotted path into DB / SC / TB (last = table)
tparts() {
  TB=${1##*.}; r=${1%.*}; [ "$r" = "$1" ] && r=""
  SC=${r##*.}; r2=${r%.*}; [ "$r2" = "$r" ] && r2=""
  DBN=${r2##*.}
}
cat_dbs() {
  case "$DRV" in
    lattice) q "SHOW DATABASES;" | jq -r '.result.databases[]?' 2>/dev/null ;;
    sqlite|duckdb) echo main ;;
    postgres) col1 "SELECT current_database()" ;;
    mysql|clickhouse) col1 "SHOW DATABASES" ;;
  esac
}
cat_schemas() {
  case "$DRV" in
    lattice) q "SHOW SCHEMAS FROM $1;" | jq -r '.result.schemas[]?' 2>/dev/null ;;
    sqlite) echo main ;;
    duckdb) col1 "SELECT schema_name FROM information_schema.schemata WHERE schema_name NOT IN ('information_schema','pg_catalog') ORDER BY 1" ;;
    postgres) col1 "SELECT schema_name FROM information_schema.schemata WHERE schema_name NOT IN ('pg_catalog','information_schema') AND schema_name NOT LIKE 'pg_toast%' ORDER BY 1" ;;
    mysql|clickhouse) echo "$1" ;;
  esac
}
# object-type filter of the explorer (all | tables | views), written by tools.sh typef_set
TYPEF="${ZAP_STUDIO_TYPEF:-$HOME/.config/zap-studio/typefilter}"
cat_views() {
  tparts "$1.x"
  case "$DRV" in
    sqlite) col1 "SELECT name FROM sqlite_master WHERE type = 'view' ORDER BY 1" ;;
    duckdb|postgres|mysql) col1 "SELECT table_name FROM information_schema.tables WHERE table_schema='$(sq "$SC")' AND table_type = 'VIEW' ORDER BY 1" ;;
    clickhouse) col1 "SELECT name FROM system.tables WHERE database='$(sq "$SC")' AND engine LIKE '%View' ORDER BY 1" ;;
  esac
}
cat_tables_f() {
  all=$(cat_tables "$1"); tf=$(cat "$TYPEF" 2>/dev/null)
  case "$tf" in
    views) cat_views "$1" ;;
    tables) vf=$(mktemp); cat_views "$1" > "$vf"; printf '%s\n' "$all" | grep -vxF -f "$vf"; rm -f "$vf" ;;
    *) printf '%s\n' "$all" ;;
  esac
}
# schema cache: schemas / tables / columns per connection, ZAP_STUDIO_CACHE_TTL seconds (default 300, 0 = off); cleared on refresh and after DDL
CACHE="${ZAP_STUDIO_CACHE:-${XDG_CACHE_HOME:-$HOME/.cache}/zap-studio/schema}"
cached() { # cached KIND FN ARG
  ttl="${ZAP_STUDIO_CACHE_TTL:-300}"
  an=$(head -1 "$ACTIVE" 2>/dev/null); tf=$(cat "$TYPEF" 2>/dev/null)
  key=$(printf '%s|%s|%s|%s|%s|%s' "$an" "$DRV" "$CF" "$CD" "$3" "$tf" | cksum | cut -d' ' -f1)
  f="$CACHE/$1.$key"
  if [ "$ttl" -ge 60 ] && [ -s "$f" ] && [ -z "$(find "$f" -mmin +$((ttl / 60)) 2>/dev/null)" ]; then cat "$f"; return; fi
  conn_prep
  o=$($2 "$3")
  [ "$ttl" -ge 60 ] && [ -n "$o" ] && { mkdir -p "$CACHE"; printf '%s\n' "$o" > "$f"; }
  printf '%s\n' "$o"
}
cat_tables() {
  tparts "$1.x"
  case "$DRV" in
    lattice) q "SHOW TABLES FROM $1;" | jq -r '.result.tables[]?' 2>/dev/null ;;
    sqlite) col1 "SELECT name FROM sqlite_master WHERE type IN ('table','view') AND name NOT LIKE 'sqlite_%' ORDER BY 1" ;;
    duckdb|postgres) col1 "SELECT table_name FROM information_schema.tables WHERE table_schema='$(sq "$SC")' ORDER BY 1" ;;
    mysql) col1 "SELECT table_name FROM information_schema.tables WHERE table_schema='$(sq "$SC")' ORDER BY 1" ;;
    clickhouse) col1 "SELECT name FROM system.tables WHERE database='$(sq "$SC")' ORDER BY 1" ;;
  esac
}
cat_columns() {
  tparts "$1"
  case "$DRV" in
    lattice) q "DESCRIBE $1;" | jq -r '.result.columns[]? | "\(.name)|\(.type)"' 2>/dev/null ;;
    sqlite) nty "SELECT name AS name, type AS type FROM pragma_table_info('$(sq "$TB")')" ;;
    duckdb|postgres) nty "SELECT column_name AS name, data_type AS type FROM information_schema.columns WHERE table_schema='$(sq "${SC:-public}")' AND table_name='$(sq "$TB")' ORDER BY ordinal_position" ;;
    mysql) nty "SELECT column_name AS name, data_type AS type FROM information_schema.columns WHERE table_schema='$(sq "$SC")' AND table_name='$(sq "$TB")' ORDER BY ordinal_position" ;;
    clickhouse) nty "SELECT name AS name, type AS type FROM system.columns WHERE database='$(sq "$SC")' AND table='$(sq "$TB")'" ;;
  esac
}

# $order: column order from the SQL text, $sc/$sd: sort column + asc|desc, $fl: lower-case filter substring
GRID='
def cell: (if . == null then "NULL" elif type == "string" then . elif (type == "number" or type == "boolean") then tostring else tojson end) | gsub("[\t\r\n]"; " ");
def ty: if type == "number" then "n" else "s" end;
(if .ok == false then {cols: ["error"], types: ["s"], rows: [[.error]]}
 elif ((.result.result | type) == "array") then
   (.result.result) as $a
   | (if ($a | length) == 0 then [] else ($a[0] | keys_unsorted) end) as $k0
   | ([$order[] | select(. as $x | $k0 | index($x))] + ($k0 - $order)) as $c
   | ([$a[] | select($fl == "" or (to_entries | any(.value | tostring | ascii_downcase | contains($fl))))]) as $f
   | (if $sc != "" and ($c | index($sc)) then ($f | sort_by(.[$sc]) | if $sd == "desc" then reverse else . end) else $f end) as $s
   | {cols: $c, types: [$c[] | . as $k | ($a[0][$k] | ty)], rows: [$s[] | . as $r | [$c[] | $r[.]]], total: ($a | length)}
 elif ((.result | type) == "object") then {cols: ["key", "value"], types: ["s", "s"], rows: [.result | to_entries[] | [.key, .value]]}
 else {cols: ["result"], types: ["s"], rows: [[.]]} end)
| (.cols | join("\t")), (.types | join("\t")), (.rows[] | map(cell) | join("\t"))'

# select-list column names of a SELECT in FILE (aliases honoured, `*` expanded through DESCRIBE) as a JSON array
order_of() {
  meta=$(grep -v '^[[:space:]]*--' "$1" | jq -Rsc '
    gsub("\n"; " ") as $s
    | ($s | capture("(?i)select\\s+(?<c>.*?)\\s+from\\s+(?<t>[^\\s;]+)")? // null) as $m
    | if $m == null then {items: [], t: ""} else
        {t: $m.t, items: [$m.c | scan("(?:[^,(]|\\([^)]*\\))+") | gsub("^\\s+|\\s+$"; "")
          | if test("\\s+as\\s+"; "i") then sub("(?i).*\\s+as\\s+"; "") elif test("^[A-Za-z_][A-Za-z_0-9]*\\.") then sub("^[^.]*\\."; "") else . end]} end' 2>/dev/null) || meta='{"items":[],"t":""}'
  star='[]'
  if printf '%s' "$meta" | jq -e '.items | index("*")' >/dev/null 2>&1; then
    t=$(printf '%s' "$meta" | jq -r .t)
    star=$(cat_columns "$t" | cut -d'|' -f1 | jq -Rsc 'split("\n") | map(select(length > 0))' 2>/dev/null) || star='[]'
  fi
  printf '%s' "$meta" | jq -c --argjson star "${star:-[]}" '.items | map(if . == "*" then $star[] else . end)' 2>/dev/null || echo '[]'
}


# ---- ER model, snippets, audit, imports ------------------------------------------------------------------
SNIPS="${ZAP_STUDIO_SNIPPETS:-$HOME/.config/zap-studio/snippets}"
AUDIT="${ZAP_STUDIO_AUDIT:-$HOME/.local/share/zap-studio/audit.log}"
safe_name() { printf '%s' "$1" | tr -c 'A-Za-z0-9_-' '_'; }
ensure_snips() {
  [ -d "$SNIPS" ] && return 0
  mkdir -p "$SNIPS"
  printf -- '-- recipe: top customers by orders\nSELECT customer_id, COUNT(*) AS orders\nFROM orders\nGROUP BY 1 ORDER BY 2 DESC LIMIT 20;\n' > "$SNIPS/top_customers.sql"
  printf -- '-- recipe: revenue by day\nSELECT DATE(created_at) AS day, SUM(amount) AS revenue\nFROM payments\nGROUP BY 1 ORDER BY 1 DESC LIMIT 30;\n' > "$SNIPS/revenue_by_day.sql"
  printf -- '-- recipe: null audit (edit table and column)\nSELECT COUNT(*) AS nulls FROM my_table WHERE my_col IS NULL;\n' > "$SNIPS/null_audit.sql"
  printf -- '-- recipe: duplicate keys\nSELECT id, COUNT(*) AS n FROM my_table\nGROUP BY id HAVING COUNT(*) > 1;\n' > "$SNIPS/duplicate_keys.sql"
  printf -- '-- recipe: feature table template\nCREATE TABLE features_user_daily (\n  user_id INTEGER NOT NULL,\n  day TEXT NOT NULL,\n  features TEXT NOT NULL\n);\n' > "$SNIPS/feature_table.sql"
  printf -- '-- recipe: parameters (Run asks for the values)\nSELECT * FROM my_table WHERE id = :id;\n' > "$SNIPS/params.sql"
}
# foreign keys of a schema as `table|col|reftable|refcol`
er_edges() {
  case "$DRV" in
    sqlite) sqlj "SELECT m.name AS t, f.\"from\" AS c, f.\"table\" AS rt, f.\"to\" AS rc FROM sqlite_master m, pragma_foreign_key_list(m.name) f WHERE m.type='table'" ;;
    postgres|duckdb) sqlj "SELECT kcu.table_name AS t, kcu.column_name AS c, ccu.table_name AS rt, ccu.column_name AS rc FROM information_schema.table_constraints tc JOIN information_schema.key_column_usage kcu ON tc.constraint_name = kcu.constraint_name JOIN information_schema.constraint_column_usage ccu ON ccu.constraint_name = tc.constraint_name WHERE tc.constraint_type = 'FOREIGN KEY' AND tc.table_schema = '$(sq "$1")'" ;;
    mysql) sqlj "SELECT table_name AS t, column_name AS c, referenced_table_name AS rt, referenced_column_name AS rc FROM information_schema.key_column_usage WHERE referenced_table_name IS NOT NULL AND table_schema = '$(sq "$1")'" ;;
    *) echo '{"ok":true,"result":{"result":[]}}' ;;
  esac | jq -r '.result.result[]? | "\(.t)|\(.c)|\(.rt)|\(.rc)"' 2>/dev/null
}

case "${1:-}" in
  ping)
    if [ "$DRV" = lattice ]; then intent --kind chat.ping; else sqlj "SELECT 1 AS ok"; fi ;;
  status) if [ "$DRV" = lattice ]; then intent --kind zap.status; else sqlj "SELECT 1 AS ok"; fi ;;
  dump_db|restore_db)
    # dump_db FILE [schema]  /  restore_db FILE: FILE holds the dump path on its first line
    P=$(head -1 "$2")
    [ -n "$P" ] || { echo "path required"; exit 0; }
    cli() { # name -> absolute path of a client tool, or empty
      c=$(command -v "$1" 2>/dev/null) && { echo "$c"; return; }
      for d in /usr/lib/postgresql/*/bin /usr/pgsql-*/bin /usr/local/bin /opt/homebrew/bin; do [ -x "$d/$1" ] && { echo "$d/$1"; return; }; done; }
    need() { B=$(cli "$1"); [ -n "$B" ] || { echo "$1 not found - install the $DRV client tools (postgresql-client / mysql-client / sqlite3) and put them on PATH"; exit 0; }; }
    conn_prep
    SO=""; [ "${3:-}" = schema ] && SO=1
    if [ "$1" = dump_db ]; then
      case "$DRV" in
        sqlite) need sqlite3; if [ -n "$SO" ]; then "$B" "$CF" .schema > "$P" 2> "$P.err"; else "$B" "$CF" .dump > "$P" 2> "$P.err"; fi ;;
        postgres) need pg_dump; PGPASSWORD="$CW" "$B" -h "${CH:-127.0.0.1}" -p "${CP:-5432}" -U "${CU:-postgres}" -d "${CD:-postgres}" --no-owner --no-acl ${SO:+--schema-only} -f "$P" 2> "$P.err" ;;
        mysql) need mysqldump; GP=""; "$B" --help 2>&1 | grep -q set-gtid-purged && GP=--set-gtid-purged=OFF; [ -n "$CD" ] || { echo "select a database first (connection database field)"; exit 0; }; MYSQL_PWD="$CW" "$B" $MYSSL -h "${CH:-127.0.0.1}" -P "${CP:-3306}" -u "${CU:-root}" ${SO:+--no-data} $GP "$CD" > "$P" 2> "$P.err";;
        *) echo "dump is available for sqlite, postgres and mysql (driver: $DRV)"; exit 0 ;;
      esac
      rc=$?
      [ $rc -eq 0 ] && echo "dumped ${SO:+schema of }$DRV database to $P ($(wc -c < "$P" | tr -d ' ') bytes)" || echo "dump failed (exit $rc): $(head -c 400 "$P.err")"
      rm -f "$P.err"
    else
      [ -f "$P" ] || { echo "no such file: $P"; exit 0; }
      case "$DRV" in
        sqlite) need sqlite3; o=$("$B" "$CF" < "$P" 2>&1) ;;
        postgres) need psql; o=$(PGPASSWORD="$CW" "$B" -h "${CH:-127.0.0.1}" -p "${CP:-5432}" -U "${CU:-postgres}" -d "${CD:-postgres}" -v ON_ERROR_STOP=1 -q -f "$P" 2>&1) ;;
        mysql) need mysql; [ -n "$CD" ] || { echo "select a database first (connection database field)"; exit 0; }; o=$(MYSQL_PWD="$CW" "$B" $MYSSL -h "${CH:-127.0.0.1}" -P "${CP:-3306}" -u "${CU:-root}" "$CD" < "$P" 2>&1) ;;
        *) echo "restore is available for sqlite, postgres and mysql (driver: $DRV)"; exit 0 ;;
      esac
      rc=$?
      [ $rc -eq 0 ] && echo "restored $P into the active $DRV database" || echo "restore failed (exit $rc): $(printf '%s' "$o" | head -c 400)"
    fi ;;
  dba_list)
    # DBA views for the active driver (dba.sql sections "## driver view") as palette lines
    awk -v d="$DRV" '/^## / { if ($2 == d) { v = $3; l = v; gsub("-", " ", l); print "DBA: " d " " l "|click:dba." v "|" } }' "$(dirname "$0")/dba.sql" ;;
  dba_sql)
    awk -v d="$DRV" -v v="$2" '/^## / { on = ($2 == d && $3 == v); next } on { print }' "$(dirname "$0")/dba.sql" ;;
  tx_state) [ -f "$TXF" ] && echo manual || echo auto ;;
  tx_begin)
    conn_prep
    [ -f "$TXF" ] && { echo "a manual transaction is already open"; exit 0; }
    case "$DRV" in
      sqlite) bcall sql_open tx sqlite3 -json "$CF" >/dev/null ;;
      postgres) bcall sql_open tx "PGPASSWORD=$CW" ${TLS:+"PGSSLMODE=$TLS"} psql -h "${CH:-127.0.0.1}" -p "${CP:-5432}" -U "${CU:-postgres}" -d "${CD:-postgres}" -X -q --csv >/dev/null ;;
      mysql) bcall sql_open tx "MYSQL_PWD=$CW" mysql $MYSSL -h "${CH:-127.0.0.1}" -P "${CP:-3306}" -u "${CU:-root}" ${CD:+"$CD"} -B --raw >/dev/null ;;
      *) echo "manual transactions are not supported by the $DRV driver (sqlite, postgres, mysql only)"; exit 0 ;;
    esac
    o=$(bcall sql_run tx "BEGIN;")
    mkdir -p "$(dirname "$TXF")"; : > "$TXF"; echo "manual transaction open: Run executes inside it until you commit or roll back" ;;
  tx_commit|tx_rollback)
    [ -f "$TXF" ] || { echo "no manual transaction is open"; exit 0; }
    w=COMMIT; [ "$1" = tx_rollback ] && w=ROLLBACK
    o=$(bcall sql_run tx "$w;"); bcall sql_close tx >/dev/null; rm -f "$TXF"
    echo "$w done"; [ -n "$o" ] && echo "$o" ;;
  exec)
    TXN=""; RB=""; [ "${3:-}" = txn ] && TXN=1; [ "${3:-}" = rollback ] && { TXN=1; RB=1; }
    t0=$(now)
    { mkdir -p "$(dirname "$AUDIT")"; printf '%s\t%s\t%s\t%s\n' "$(date +%FT%T)" "$(cat "$ACTIVE" 2>/dev/null | head -1)" "$DRV" "$(grep -v '^[[:space:]]*--' "$2" | tr '\n\t' '  ' | sed 's/  */ /g')" >> "$AUDIT"; } 2>/dev/null
    sqltext=$(grep -v '^[[:space:]]*--' "$2")
    printf '%s' "$sqltext" | grep -qiE '^[[:space:]]*(create|alter|drop|rename)[[:space:]]' && rm -rf "$CACHE"
    [ -n "$TXN" ] && { [ "$DRV" = lattice ] && sqltext="BEGIN; $sqltext" || sqltext="BEGIN; $sqltext $([ -n "$RB" ] && echo ROLLBACK || echo COMMIT);"; }
    out=$(sqlj "$sqltext")
    t1=$(now)
    echo $(( (t1 - t0) / 1000000 ))
    printf '%s\n' "$out"
    ;;
  grid)
    # grid RAWFILE [ORDFILE [CTLFILE]]   ORDFILE = JSON column order (see `order`), CTLFILE lines: sort column / asc|desc / filter
    ord='[]'; sc=''; sd=''; fl=''
    [ -n "${3:-}" ] && [ -f "$3" ] && ord=$(cat "$3")
    if [ -n "${4:-}" ] && [ -f "$4" ]; then
      sc=$(sed -n 1p "$4"); sd=$(sed -n 2p "$4"); fl=$(sed -n 3p "$4" | tr 'A-Z' 'a-z')
    fi
    jq -r --argjson order "$ord" --arg sc "$sc" --arg sd "$sd" --arg fl "$fl" "$GRID" "$2" 2>/dev/null || { echo "output"; cat "$2"; } ;;
  order) order_of "$2" > "$3" ;;
  hist_add)
    # hist_add FILE: one flattened line per statement, newest first, no duplicates, 100 kept
    H="${ZAP_STUDIO_HIST:-$HOME/.local/share/zap-studio/history}"
    mkdir -p "$(dirname "$H")"
    line=$(grep -v '^[[:space:]]*--' "$2" | tr '\n\t' '  ' | sed 's/  */ /g; s/^ //; s/ $//')
    [ -n "$line" ] || exit 0
    { printf '%s\n' "$line"; [ -f "$H" ] && grep -vxF -- "$line" "$H"; } | head -100 > "$H.new" && mv "$H.new" "$H"
    ;;
  hist_list)
    H="${ZAP_STUDIO_HIST:-$HOME/.local/share/zap-studio/history}"
    [ -f "$H" ] && head -40 "$H" ;;
  theme_get)
    C="${ZAP_STUDIO_CFG:-$HOME/.config/zap-studio/theme}"
    [ -f "$C" ] && head -1 "$C" || echo 0 ;;
  theme_set)
    C="${ZAP_STUDIO_CFG:-$HOME/.config/zap-studio/theme}"
    mkdir -p "$(dirname "$C")" && printf '%s\n' "$2" > "$C" ;;
  pretty) jq . "$2" 2>/dev/null || cat "$2" ;;
  dbs) cat_dbs ;;
  schemas) cached schemas cat_schemas "$2" ;;
  tables) cached tables cat_tables_f "$2" ;;
  columns) cached columns cat_columns "$2" ;;
  cache_clear) rm -rf "$CACHE"; echo cleared ;;
  er)
    # er DB.SCHEMA -> `T|table|col:type,...` per table (max 16) then `E|table|col|reftable|refcol`
    tparts "$2.x"; n=0
    for t in $(cat_tables "$2" | head -16); do
      cs=$(cat_columns "$2.$t" | head -14 | awk -F'|' '{ printf "%s%s:%s", (NR > 1 ? "," : ""), $1, $2 }')
      printf 'T|%s|%s\n' "$t" "$cs"
    done
    er_edges "$SC" | awk -F'|' '{ print "E|" $0 }' ;;
  snip_list) ensure_snips; ls "$SNIPS" 2>/dev/null | sed -n 's/\.sql$//p' ;;
  snip_get) ensure_snips; f="$SNIPS/$(safe_name "$2").sql"; [ -f "$f" ] && cat "$f" ;;
  snip_save)
    ensure_snips; n=$(safe_name "$2"); [ -n "$n" ] && cp "$3" "$SNIPS/$n.sql" && echo "$n" ;;
  audit_export)
    mkdir -p "$(dirname "$AUDIT")"; touch "$AUDIT"
    python3 -c '
import csv, sys
w = csv.writer(open(sys.argv[2], "w", newline=""))
w.writerow(["time", "connection", "driver", "sql"])
for l in open(sys.argv[1]):
    p = l.rstrip("\n").split("\t", 3)
    if len(p) == 4: w.writerow(p)' "$AUDIT" "$2" && wc -l < "$AUDIT" ;;
  dg_import)
    # import JetBrains dataSources.xml (no passwords) into the saved connections; prints how many were new
    mkdir -p "$(dirname "$CONNS")"; touch "$CONNS"
    python3 - "$CONNS" "${ZAP_DG_ROOT:-$HOME/.config/JetBrains}" <<'PYEOF'
import glob, os, re, sys, xml.etree.ElementTree as ET
conns, root = sys.argv[1], sys.argv[2]
have = {l.split("|")[0] for l in open(conns) if l.strip()}
files = glob.glob(os.path.join(root, "*", "projects", "*", ".idea", "dataSources.xml")) + glob.glob(os.path.join(root, "**", "dataSources.xml"), recursive=True)
dmap = {"postgresql": "postgres", "postgres": "postgres", "mysql": "mysql", "mariadb": "mysql", "sqlite": "sqlite", "clickhouse": "clickhouse", "duckdb": "duckdb"}
new = 0
out = open(conns, "a")
for f in sorted(set(files)):
    try: tree = ET.parse(f)
    except Exception: continue
    for ds in tree.iter("data-source"):
        name = ds.get("name") or ""
        ref = (ds.findtext("driver-ref") or "").lower()
        url = ds.findtext("jdbc-url") or ""
        drv = dmap.get(ref)
        if not drv or not name or name in have or "|" in name: continue
        host = port = db = file = ""
        user = ds.findtext("user-name") or ""
        m = re.match(r"jdbc:[a-z]+:(?://)?([^:/;]+)(?::(\d+))?/?([^?;]*)", url)
        if drv in ("sqlite", "duckdb"):
            file = re.sub(r"^jdbc:[a-z]+:", "", url)
        elif m:
            host, port, db = m.group(1), m.group(2) or "", m.group(3) or ""
        out.write("|".join([name, drv, host, port, db, user, "", file]) + "\n")
        have.add(name); new += 1
print(new)
PYEOF
    chmod 600 "$CONNS" ;;
  import_csv)
    # import_csv FILE TABLE -> CREATE TABLE + INSERT statements (first 500 rows) on stdout
    python3 - "$2" "$3" "$DRV" <<'PYEOF'
import csv, sys
path, table, drv = sys.argv[1:4]
ti, tf, tt = ("i64", "f64", "text") if drv == "lattice" else ("INTEGER", "REAL", "TEXT")
rows = list(csv.reader(open(path, newline="")))
if not rows: sys.exit(0)
h, body = rows[0], rows[1:501]
def kind(i):
    vals = [r[i] for r in body if i < len(r) and r[i] != ""]
    if vals and all(v.lstrip("-").isdigit() for v in vals): return ti
    try:
        [float(v) for v in vals]
        if vals: return tf
    except ValueError: pass
    return tt
ks = [kind(i) for i in range(len(h))]
cn = [c.strip().replace(" ", "_") for c in h]
print("CREATE TABLE %s (%s);" % (table, ", ".join("%s %s" % (cn[i], ks[i]) for i in range(len(h)))))
for r in body:
    v = []
    for i in range(len(h)):
        x = r[i] if i < len(r) else ""
        v.append("NULL" if x == "" else x if ks[i] in (ti, tf) else "'" + x.replace("'", "''") + "'")
    print("INSERT INTO %s (%s) VALUES (%s);" % (table, ", ".join(cn), ", ".join(v)))
PYEOF
    ;;
  driver) echo "$DRV" ;;
  conn_active) [ -f "$ACTIVE" ] && head -1 "$ACTIVE" || true ;;
  conn_list)
    an=""; [ -f "$ACTIVE" ] && an=$(head -1 "$ACTIVE")
    [ -f "$CONNS" ] && awk -F'|' -v a="$an" '{ printf "%s|%s|%s|%s|%s|%s|%s|%d|%s\n", $1, $2, $3, $4, $5, $6, $8, ($1 == a), $9 }' "$CONNS" ;;
  conn_get) [ -f "$CONNS" ] && awk -F'|' -v n="$2" '$1 == n { printf "%s|%s|%s|%s|%s|%s|%s|%s\n", $1, $2, $3, $4, $5, $6, $8, $9; exit }' "$CONNS" ;;
  conn_role) [ -n "$ROLE" ] && echo "$ROLE" || echo admin ;;
  conn_save)
    # FILE holds one record line; an empty password keeps the stored one
    new=$(head -1 "$2"); nm=$(printf '%s' "$new" | cut -d'|' -f1)
    [ -n "$nm" ] || { echo "name required" >&2; exit 1; }
    mkdir -p "$(dirname "$CONNS")"; umask 077; touch "$CONNS"
    pw=$(printf '%s' "$new" | cut -d'|' -f7)
    if [ -z "$pw" ]; then
      old=$(awk -F'|' -v n="$nm" '$1 == n { print $7; exit }' "$CONNS")
      new=$(printf '%s' "$new" | awk -F'|' -v OFS='|' -v p="$old" '{ $7 = p; print }')
    fi
    { grep -v "^$nm|" "$CONNS"; printf '%s\n' "$new"; } > "$CONNS.new" && mv "$CONNS.new" "$CONNS"; chmod 600 "$CONNS"
    rm -f "$2" ;;
  conn_del)
    [ -f "$CONNS" ] && { grep -v "^$2|" "$CONNS" > "$CONNS.new"; mv "$CONNS.new" "$CONNS"; }
    [ -f "$ACTIVE" ] && [ "$(head -1 "$ACTIVE")" = "$2" ] && rm -f "$ACTIVE"; true ;;
  conn_test)
    # FILE holds one record; run SELECT 1 with it (nothing is saved)
    apply_rec "$(head -1 "$2")"
    if [ "$DRV" = lattice ]; then intent --kind chat.ping; else sqlj "SELECT 1 AS ok"; fi ;;
  conn_use)
    mkdir -p "$(dirname "$ACTIVE")"
    if [ "$2" = "-" ]; then rm -f "$ACTIVE"; else printf '%s\n' "$2" > "$ACTIVE"; fi ;;
  *) echo "usage: lattice.sh ping|status|exec FILE|order SQL OUT|grid RAW [ORD [CTL]]|hist_add FILE|hist_list|pretty FILE|dbs|schemas DB|tables DB.SCHEMA|columns DB.SCHEMA.TABLE" >&2; exit 2 ;;
esac
exit 0
exit 0
