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
# opts: `tls=MODE;ca=PEM;cert=PEM;key=PEM;role=viewer|editor|admin;ssh=[ssh options] user@host` (all optional, ';' separated; paths without ';' or spaces)
#   ca = extra trusted CA for tls=verify-*; cert + key = client certificate (mutual TLS). postgres, mysql, clickhouse, mongo, redis, http engines; mssql honours ca only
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
OPTS=""; TLS=""; ROLE=""; SSH=""; SRH=""; SRP=""; MYSSL=""; CHSEC=""; TCA=""; TCERT=""; TKEY=""
opt() { printf '%s' "$OPTS" | tr ';' '\n' | sed -n "s/^$1=//p" | head -1; }
apply_rec() {
  rec="$1"
  [ -n "$rec" ] || return 0
  DRV=$(printf '%s' "$rec" | cut -d'|' -f2); CH=$(printf '%s' "$rec" | cut -d'|' -f3); CP=$(printf '%s' "$rec" | cut -d'|' -f4)
  CD=$(printf '%s' "$rec" | cut -d'|' -f5); CU=$(printf '%s' "$rec" | cut -d'|' -f6); CW=$(printf '%s' "$rec" | cut -d'|' -f7)
  CF=$(printf '%s' "$rec" | cut -d'|' -f8)
  OPTS=$(printf '%s' "$rec" | cut -d'|' -f9)
  TLS=$(opt tls); ROLE=$(opt role); SSH=$(opt ssh); SRH="$CH"; SRP="$CP"; MYSSL=""; CHSEC=""
  TCA=$(opt ca); TCERT=$(opt cert); TKEY=$(opt key)
  unset PGSSLROOTCERT PGSSLCERT PGSSLKEY
  [ -n "$TCA" ] && export PGSSLROOTCERT="$TCA"; [ -n "$TCERT" ] && export PGSSLCERT="$TCERT"; [ -n "$TKEY" ] && export PGSSLKEY="$TKEY"
  case "$TLS" in
    ""|prefer) ;;
    *) export PGSSLMODE="$TLS"
       case "$TLS" in disable) MYSSL="--ssl-mode=DISABLED" ;; allow) MYSSL="--ssl-mode=PREFERRED" ;; require) MYSSL="--ssl-mode=REQUIRED"; CHSEC="--secure --accept-invalid-certificate" ;; verify-ca) MYSSL="--ssl-mode=VERIFY_CA"; CHSEC="--secure" ;; verify-full) MYSSL="--ssl-mode=VERIFY_IDENTITY"; CHSEC="--secure" ;; esac ;;
  esac
  # ca / client certificate for the CLIs that take flags (mysql) or a config file (clickhouse-client); the others read env (PG*, ZE_*)
  if [ -n "$MYSSL" ]; then
    [ -n "$TCA" ] && MYSSL="$MYSSL --ssl-ca=$TCA"; [ -n "$TCERT" ] && MYSSL="$MYSSL --ssl-cert=$TCERT"; [ -n "$TKEY" ] && MYSSL="$MYSSL --ssl-key=$TKEY"
  fi
  if [ -n "$CHSEC" ] && [ -n "$TCA$TCERT$TKEY" ]; then
    chx="${TMPDIR:-/tmp}/zap_chtls_$(printf '%s' "$TCA|$TCERT|$TKEY" | cksum | cut -d' ' -f1).xml"
    { printf '<config><openSSL><client><loadDefaultCAFile>true</loadDefaultCAFile>'
      [ -n "$TCA" ] && printf '<caConfig>%s</caConfig>' "$TCA"
      [ -n "$TCERT" ] && printf '<certificateFile>%s</certificateFile>' "$TCERT"
      [ -n "$TKEY" ] && printf '<privateKeyFile>%s</privateKeyFile>' "$TKEY"
      printf '<verificationMode>%s</verificationMode></client></openSSL></config>\n' "$([ "$TLS" = require ] && echo none || echo relaxed)"; } > "$chx"
    CHSEC="$CHSEC --config-file=$chx"
  fi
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
def unesc(x):
    # mysql -B escapes backslash, newline, tab and NUL inside values
    if "\\" not in x: return x
    m = {"n": "\n", "t": "\t", "0": "\0", "\\": "\\"}
    o, i = [], 0
    while i < len(x):
        if x[i] == "\\" and i + 1 < len(x) and x[i + 1] in m: o.append(m[x[i + 1]]); i += 2
        else: o.append(x[i]); i += 1
    return "".join(o)
if mode == "tsv":
    rows = [[unesc(c) if c != "NULL" else c for c in ln.split("\t")] for ln in d.split("\n") if ln != ""]
else:
    rows = list(csv.reader(io.StringIO(d), delimiter=","))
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
# engines without a CLI (HTTP / wire protocols) live in engines.py; the password goes through the environment
EN="$(dirname "$0")/engines.py"
is_eng() { case "$DRV" in chhttp|elasticsearch|trino|bigquery|snowflake|redis|mongo|mssql) return 0 ;; esac; return 1; }
eng() { ZE_QUERY_ID="${ZAP_JOB_TAG:+zapjob-$ZAP_JOB_TAG}" ZE_HOST="$CH" ZE_PORT="$CP" ZE_DB="$CD" ZE_USER="$CU" ZE_PASS="$CW" ZE_TLS="$TLS" ZE_CA="$TCA" ZE_CERT="$TCERT" ZE_KEY="$TKEY" python3 "$EN" "$DRV" "$@"; }
engq() { # engq QUERY -> Lattice JSON
  f=$(mktemp); printf '%s\n' "$1" > "$f"
  o=$(eng sql "$f" 2>"$f.err") && printf '%s' "$o" | wrapj || errj "$(cat "$f.err")"
  rm -f "$f" "$f.err"
}
pingq() { case "$DRV" in redis) echo "PING" ;; mongo) echo "ping" ;; elasticsearch) echo "GET /" ;; *) echo "SELECT 1 AS ok" ;; esac; }
# SSH tunnel for this connection: the bridge keeps `ssh -N -L` alive; the driver then talks to 127.0.0.1:LOCAL
conn_prep() {
  [ -n "$SSH" ] || return 0
  case "$DRV" in sqlite|duckdb|lattice) return 0 ;; esac
  rp="$SRP"; [ -n "$rp" ] || case "$DRV" in postgres) rp=5432 ;; mysql) rp=3306 ;; clickhouse) rp=9000 ;; chhttp) rp=8123 ;; mssql) rp=1433 ;; redis) rp=6379 ;; mongo) rp=27017 ;; elasticsearch) rp=9200 ;; trino) rp=8080 ;; esac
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
      o=$(MYSQL_PWD="$CW" mysql --comments $MYSSL -h "${CH:-127.0.0.1}" -P "${CP:-3306}" -u "${CU:-root}" ${CD:+"$CD"} -B -e "$1" 2>&1) && printf '%s' "$o" | tabj tsv | wrapj || errj "$o" ;;
    clickhouse)
      o=$(clickhouse-client $CHSEC --host "${CH:-127.0.0.1}" --port "${CP:-9000}" --user "${CU:-default}" --password "$CW" ${CD:+-d "$CD"} --output_format_json_quote_64bit_integers=0 --format JSONEachRow -q "$1" 2>&1) && { printf '%s' "$o" | jq -sc '.' | wrapj; } || errj "$o" ;;
    chhttp|elasticsearch|trino|bigquery|snowflake|redis|mongo|mssql) engq "$1" ;;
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
# show system objects (pg_catalog, information_schema, mysql, system, sqlite_*) in the explorer: ZAP_STUDIO_SYSF holds 1 when on
SYSF="${ZAP_STUDIO_SYSF:-$HOME/.config/zap-studio/showsys}"
sysobj_on() { [ "$(head -1 "$SYSF" 2>/dev/null)" = 1 ]; }
nosys() { if sysobj_on; then cat; else grep -vixE "$1"; fi; }
cat_dbs() {
  case "$DRV" in
    lattice) q "SHOW DATABASES;" | jq -r '.result.databases[]?' 2>/dev/null ;;
    sqlite|duckdb) echo main ;;
    postgres) col1 "SELECT current_database()" ;;
    mysql) col1 "SHOW DATABASES" | nosys 'information_schema|mysql|performance_schema|sys' ;;
    clickhouse) col1 "SHOW DATABASES" | nosys 'system|information_schema' ;;
    chhttp|elasticsearch|trino|bigquery|snowflake|redis|mongo|mssql) eng dbs 2>/dev/null ;;
  esac
}
cat_schemas() {
  case "$DRV" in
    lattice) q "SHOW SCHEMAS FROM $1;" | jq -r '.result.schemas[]?' 2>/dev/null ;;
    sqlite) echo main ;;
    duckdb) col1 "SELECT schema_name FROM information_schema.schemata ORDER BY 1" | nosys 'information_schema|pg_catalog' ;;
    postgres) col1 "SELECT schema_name FROM information_schema.schemata WHERE schema_name NOT LIKE 'pg_toast%' ORDER BY 1" | nosys 'pg_catalog|information_schema' ;;
    mysql|clickhouse) echo "$1" ;;
    chhttp|elasticsearch|trino|bigquery|snowflake|redis|mongo|mssql) eng schemas "$1" 2>/dev/null ;;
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
    chhttp) engq "SELECT name FROM system.tables WHERE database='$(sq "$SC")' AND engine LIKE '%View' ORDER BY 1" | jq -r '.result.result[]? | .name' ;;
    trino|snowflake|bigquery|mssql) col1 "SELECT table_name FROM information_schema.tables WHERE table_schema='$(sq "$SC")' AND table_type = 'VIEW' ORDER BY 1" ;;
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
  an=$(head -1 "$ACTIVE" 2>/dev/null); tf="$(cat "$TYPEF" 2>/dev/null)$(head -1 "$SYSF" 2>/dev/null)"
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
    sqlite) col1 "SELECT name FROM sqlite_master WHERE type IN ('table','view') ORDER BY 1" | nosys 'sqlite_.*' ;;
    duckdb|postgres) col1 "SELECT table_name FROM information_schema.tables WHERE table_schema='$(sq "$SC")' ORDER BY 1" ;;
    mysql) col1 "SELECT table_name FROM information_schema.tables WHERE table_schema='$(sq "$SC")' ORDER BY 1" ;;
    clickhouse) col1 "SELECT name FROM system.tables WHERE database='$(sq "$SC")' ORDER BY 1" ;;
    chhttp|elasticsearch|trino|bigquery|snowflake|redis|mongo|mssql) eng tables "$1" 2>/dev/null ;;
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
    chhttp|elasticsearch|trino|bigquery|snowflake|redis|mongo|mssql) eng columns "$1" 2>/dev/null ;;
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
# audit lines never keep credentials: url passwords, password = '..' assignments, IDENTIFIED BY / PASSWORD '..' (port of the Rust redact_audit_sql)
redact() {
  sed -E \
    -e 's#(://[^:/@[:space:]]+:)[^@[:space:]]+@#\1[redacted]@#Ig' \
    -e "s#\b(password|passwd|pwd|secret|token|api[_-]?key)\b([[:space:]]*=[[:space:]]*)(['\"])[^'\"]*['\"]?#\1\2\3[redacted]\3#Ig" \
    -e "s#(IDENTIFIED[[:space:]]+BY[[:space:]]+)('[^']*'|\"[^\"]*\")#\1[redacted]#Ig" \
    -e "s#\b(PASSWORD[[:space:]]+)('[^']*'|\"[^\"]*\")#\1[redacted]#Ig"
}
audit_rotate() { [ -f "$AUDIT" ] && [ "$(wc -c < "$AUDIT")" -gt 5242880 ] && mv -f "$AUDIT" "$AUDIT.1"; return 0; }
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
    if [ "$DRV" = lattice ]; then intent --kind chat.ping; else sqlj "$(pingq)"; fi ;;
  status) if [ "$DRV" = lattice ]; then intent --kind zap.status; else sqlj "$(pingq)"; fi ;;
  structure) . "$(dirname "$0")/structure.sh"; structure_main "$2" ;;
  ddl) . "$(dirname "$0")/structure.sh"; structure_main "$2" | awk '/^DDL$/ { on = 1; next } on' ;;
  props) . "$(dirname "$0")/structure.sh"; structure_main "$2" | awk '/^INDEXES$/ { exit } { print }' ;;
  oauth_url|oauth_open|oauth_set)
    # browser OAuth (bigquery / snowflake): oauth_url prints the authorize URL, oauth_open opens it in the browser, oauth_set FILE stores the pasted token
    OF="${ZAP_STUDIO_OAUTH:-${XDG_CONFIG_HOME:-$HOME/.config}/zap-studio/oauth}"
    case "$DRV" in
      bigquery) KEY=BIGQUERY_ACCESS_TOKEN
        cid="${ZAP_GOOGLE_CLIENT_ID:-${GOOGLE_CLIENT_ID:-}}"; red="${ZAP_OAUTH_REDIRECT_URI:-http://localhost}"
        pct() { python3 -c 'import sys,urllib.parse as u; print(u.quote(sys.argv[1], safe="-_.~"))' "$1"; }
        URL=""; [ -n "$cid" ] && URL="https://accounts.google.com/o/oauth2/v2/auth?response_type=token&client_id=$(pct "$cid")&redirect_uri=$(pct "$red")&scope=$(pct https://www.googleapis.com/auth/bigquery)&prompt=consent" ;;
      snowflake) KEY=SNOWFLAKE_TOKEN; URL="https://app.snowflake.com/" ;;
      *) echo "OAuth is for BigQuery and Snowflake connections: activate one first"; exit 0 ;;
    esac
    case "$1" in
      oauth_url) [ -n "$URL" ] && echo "$URL" || echo "BigQuery OAuth needs ZAP_GOOGLE_CLIENT_ID (installed-app client) and optionally ZAP_OAUTH_REDIRECT_URI" ;;
      oauth_open)
        [ -n "$URL" ] || { echo "BigQuery OAuth needs ZAP_GOOGLE_CLIENT_ID (installed-app client) and optionally ZAP_OAUTH_REDIRECT_URI"; exit 0; }
        if [ -n "${ZAP_STUDIO_OPEN:-}" ]; then "$ZAP_STUDIO_OPEN" "$URL" >/dev/null 2>&1 &
        else for b in firefox xdg-open gio sensible-browser; do command -v "$b" >/dev/null 2>&1 && { if [ "$b" = gio ]; then setsid gio open "$URL" >/dev/null 2>&1 & else setsid "$b" "$URL" >/dev/null 2>&1 & fi; break; }; done; fi
        echo "opened OAuth ($DRV): $URL - then palette: OAuth: paste token" ;;
      oauth_set)
        T=$(head -1 "$2" | tr -d '\r\n '); [ -n "$T" ] || { echo "empty token"; exit 0; }
        mkdir -p "$(dirname "$OF")"; { [ -f "$OF" ] && grep -v "^$KEY=" "$OF"; printf '%s=%s\n' "$KEY" "$T"; } > "$OF.new" && mv "$OF.new" "$OF"; chmod 600 "$OF"
        echo "$KEY stored in $OF" ;;
    esac ;;
  data_compare)
    # data_compare LEFT RIGHT (db.schema.table paths on the ACTIVE connection): <=500 rows per side keyed by primary key, rows diffed as - / + / ~
    conn_prep
    case "$DRV" in redis|mongo|elasticsearch|bigquery|snowflake|trino) echo '{"ok":false,"kind":"zap.error","error":"data compare is not available for this driver"}'; exit 0 ;; esac
    qn() { tparts "$1"; case "$DRV" in
      mysql|clickhouse|chhttp) if [ -n "$SC" ]; then printf '`%s`.`%s`' "$SC" "$TB"; else printf '`%s`' "$TB"; fi ;;
      sqlite) printf '"%s"' "$TB" ;;
      mssql) printf '[%s].[%s]' "$SC" "$TB" ;;
      *) if [ -n "$SC" ] && [ "$SC" != main ]; then printf '"%s"."%s"' "$SC" "$TB"; else printf '"%s"' "$TB"; fi ;; esac; }
    pks() { tparts "$1"; case "$DRV" in
      sqlite) col1 "SELECT name FROM pragma_table_info('$(sq "$TB")') WHERE pk > 0 ORDER BY pk" ;;
      postgres|mysql) col1 "SELECT kcu.column_name AS name FROM information_schema.table_constraints tc JOIN information_schema.key_column_usage kcu ON kcu.constraint_name = tc.constraint_name AND kcu.table_schema = tc.table_schema AND kcu.table_name = tc.table_name WHERE tc.constraint_type = 'PRIMARY KEY' AND tc.table_schema = '$(sq "${SC:-public}")' AND tc.table_name = '$(sq "$TB")' ORDER BY kcu.ordinal_position" ;;
      duckdb) col1 "SELECT unnest(constraint_column_names) AS name FROM duckdb_constraints() WHERE constraint_type = 'PRIMARY KEY' AND schema_name = '$(sq "${SC:-main}")' AND table_name = '$(sq "$TB")'" ;;
      clickhouse|chhttp) col1 "SELECT name FROM system.columns WHERE database = '$(sq "$SC")' AND table = '$(sq "$TB")' AND is_in_primary_key ORDER BY position" ;;
      mssql) col1 "SELECT c.name AS name FROM sys.indexes i JOIN sys.index_columns ic ON ic.object_id = i.object_id AND ic.index_id = i.index_id JOIN sys.columns c ON c.object_id = ic.object_id AND c.column_id = ic.column_id WHERE i.is_primary_key = 1 AND i.object_id = OBJECT_ID(N'[$(sq "${SC:-dbo}")].[$(sq "$TB")]') ORDER BY ic.key_ordinal" ;; esac; }
    side() { # side PATH -> JSON array of up to 500 rows
      P=$(pks "$1" | paste -sd, -); O=${P:-1}; Q=$(qn "$1")
      case "$DRV" in mssql) sqlj "SELECT TOP 500 * FROM $Q ORDER BY $O" ;; *) sqlj "SELECT * FROM $Q ORDER BY $O LIMIT 500" ;; esac | jq -c '.result.result // []'; }
    PL=$(pks "$2" | jq -R . | jq -sc .); L=$(side "$2"); R=$(side "$3")
    [ "$(printf '%s' "$L" | jq 'length' 2>/dev/null)" ] 2>/dev/null || { errj "could not read $2"; exit 0; }
    jq -n -c --argjson L "$L" --argjson R "$R" --argjson pk "${PL:-[]}" '
      def key($r; $i): if ($pk | length) > 0 then [$pk[] as $c | ($r[$c] | tostring)] | join("|") else "#\($i + 1)" end;
      def prev($r): [$r | to_entries[:6][] | "\(.key)=\(.value)"] | join(", ");
      def idx($a): reduce range(0; $a | length) as $i ({}; . + {(key($a[$i]; $i)): {d: ($a[$i] | tojson), p: prev($a[$i])}});
      (idx($L)) as $l | (idx($R)) as $r
      | ([$l | keys[] | select($r[.] == null) | {change: "-", key: ., left: $l[.].p, right: ""}]
       + [$r | keys[] | select($l[.] == null) | {change: "+", key: ., left: "", right: $r[.].p}]
       + [$l | keys[] | select($r[.] != null and $r[.].d != $l[.].d) | {change: "~", key: ., left: $l[.].p, right: $r[.].p}])
      | if length == 0 then [{change: "=", key: "identical in the compared sample", left: "\($L | length) rows", right: "\($R | length) rows"}] else . end' | wrapj ;;
  browse) conn_prep; if is_eng; then eng browse "$2"; fi ;;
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
        mssql) [ -n "$CD" ] || { echo "select a database first (connection database field)"; exit 0; }; eng dump "$P" ${SO:+schema} > "$P.msg" 2> "$P.err"; rc=$?; [ $rc -eq 0 ] && { cat "$P.msg"; rm -f "$P.msg" "$P.err"; exit 0; } || { echo "dump failed (exit $rc): $(head -c 400 "$P.err")"; rm -f "$P.msg" "$P.err"; exit 0; } ;;
        *) echo "dump is available for sqlite, postgres, mysql and mssql (driver: $DRV)"; exit 0 ;;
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
        mssql) o=$(eng restore "$P" 2>&1) ;;
        *) echo "restore is available for sqlite, postgres, mysql and mssql (driver: $DRV)"; exit 0 ;;
      esac
      rc=$?
      [ $rc -eq 0 ] && echo "restored $P into the active $DRV database" || echo "restore failed (exit $rc): $(printf '%s' "$o" | head -c 400)"
    fi ;;
  dba_list)
    # DBA views for the active driver (dba.sql sections "## driver view") as palette lines
    d="$DRV"; [ "$d" = chhttp ] && d=clickhouse
    awk -v d="$d" '/^## / { if ($2 == d) { v = $3; l = v; gsub("-", " ", l); print "DBA: " d " " l "|click:dba." v "|" } }' "$(dirname "$0")/dba.sql" ;;
  dba_sql)
    d="$DRV"; [ "$d" = chhttp ] && d=clickhouse
    awk -v d="$d" -v v="$2" '/^## / { on = ($2 == d && $3 == v); next } on { print }' "$(dirname "$0")/dba.sql" ;;
  tx_state) [ -f "$TXF" ] && echo manual || echo auto ;;
  tx_begin)
    conn_prep
    [ -f "$TXF" ] && { echo "a manual transaction is already open"; exit 0; }
    case "$DRV" in
      sqlite) bcall sql_open tx sqlite3 -json "$CF" >/dev/null ;;
      postgres) bcall sql_open tx "PGPASSWORD=$CW" ${TLS:+"PGSSLMODE=$TLS"} ${TCA:+"PGSSLROOTCERT=$TCA"} ${TCERT:+"PGSSLCERT=$TCERT"} ${TKEY:+"PGSSLKEY=$TKEY"} psql -h "${CH:-127.0.0.1}" -p "${CP:-5432}" -U "${CU:-postgres}" -d "${CD:-postgres}" -X -q --csv >/dev/null ;;
      mysql) bcall sql_open tx "MYSQL_PWD=$CW" mysql -n --comments $MYSSL -h "${CH:-127.0.0.1}" -P "${CP:-3306}" -u "${CU:-root}" ${CD:+"$CD"} -B >/dev/null ;;
      *) echo "manual transactions are not supported by the $DRV driver (sqlite, postgres, mysql only)"; exit 0 ;;
    esac
    o=$(bcall sql_run tx "BEGIN;")
    mkdir -p "$(dirname "$TXF")"; : > "$TXF"; echo "manual transaction open: Run executes inside it until you commit or roll back" ;;
  tx_commit|tx_rollback)
    [ -f "$TXF" ] || { echo "no manual transaction is open"; exit 0; }
    w=COMMIT; [ "$1" = tx_rollback ] && w=ROLLBACK
    o=$(bcall sql_run tx "$w;"); bcall sql_close tx >/dev/null; rm -f "$TXF"
    echo "$w done"; [ -n "$o" ] && echo "$o" ;;
  job_start)
    # job_start FILE [txn|rollback]: run `exec FILE` in the background (own process group) and wait up to ZAP_JOB_WAIT ms
    # (default 150) so quick statements finish without a UI round trip; prints done | running
    J="${ZAP_STUDIO_JOB:-${TMPDIR:-/tmp}/zap_studio_job}"
    rm -rf "$J"; mkdir -p "$J"; cp "$2" "$J/q.sql"; id="$$"; : > "$J/id"; echo "$id" > "$J/id"
    ( ZAP_JOB_TAG="$id" setsid sh -c 'sh "$0" exec "$1" ${2:-} > "$3/out.part" 2>&1; mv "$3/out.part" "$3/out"' "$0" "$J/q.sql" "${3:-}" "$J" >/dev/null 2>&1 & echo $! > "$J/pid" ) 
    w="${ZAP_JOB_WAIT:-150}"; k=0
    while [ "$k" -lt "$w" ]; do [ -f "$J/out" ] && break; sleep 0.02; k=$((k + 20)); done
    [ -f "$J/out" ] && echo done || echo running ;;
  job_poll)
    J="${ZAP_STUDIO_JOB:-${TMPDIR:-/tmp}/zap_studio_job}"
    [ -f "$J/out" ] && echo done || { [ -f "$J/q.sql" ] && echo running || echo none; } ;;
  job_out)
    J="${ZAP_STUDIO_JOB:-${TMPDIR:-/tmp}/zap_studio_job}"
    cat "$J/out" 2>/dev/null ;;
  job_cancel)
    # stop the client (own process group) and, where the engine keeps running the statement, cancel it server side
    J="${ZAP_STUDIO_JOB:-${TMPDIR:-/tmp}/zap_studio_job}"
    [ -f "$J/q.sql" ] || { echo "nothing is running"; exit 0; }
    [ -f "$J/out" ] && { echo "query already finished"; exit 0; }
    pid=$(cat "$J/pid" 2>/dev/null); tag=$(cat "$J/id" 2>/dev/null)
    conn_prep
    case "$DRV" in
      postgres) PGPASSWORD="$CW" psql -h "${CH:-127.0.0.1}" -p "${CP:-5432}" -U "${CU:-postgres}" -d "${CD:-postgres}" -X -q -At -c "SELECT pg_cancel_backend(pid) FROM pg_stat_activity WHERE query LIKE '%zap-job:$tag%' AND pid <> pg_backend_pid()" >/dev/null 2>&1 ;;
      mysql) for i in $(MYSQL_PWD="$CW" mysql $MYSSL -h "${CH:-127.0.0.1}" -P "${CP:-3306}" -u "${CU:-root}" -N -B -e "SELECT id FROM information_schema.processlist WHERE info LIKE '%zap-job:$tag%' AND id <> connection_id()" 2>/dev/null); do MYSQL_PWD="$CW" mysql $MYSSL -h "${CH:-127.0.0.1}" -P "${CP:-3306}" -u "${CU:-root}" -e "KILL QUERY $i" >/dev/null 2>&1; done ;;
      mssql) printf "SET NOCOUNT ON; DECLARE @s nvarchar(max) = N''; SELECT @s = @s + N'KILL ' + CAST(r.session_id AS nvarchar(10)) + N'; ' FROM sys.dm_exec_requests r CROSS APPLY sys.dm_exec_sql_text(r.sql_handle) t WHERE t.text LIKE N'%%zapjob-%s%%' AND r.session_id <> @@SPID; EXEC(@s)\n" "$tag" > "$J/kill.sql"; ZAP_JOB_TAG="" eng sql "$J/kill.sql" >/dev/null 2>&1 ;;
      chhttp) printf "KILL QUERY WHERE query_id = 'zapjob-%s' ASYNC\n" "$tag" > "$J/kill.sql"; ZAP_JOB_TAG="" eng sql "$J/kill.sql" >/dev/null 2>&1 ;;
      clickhouse) clickhouse-client $CHSEC --host "${CH:-127.0.0.1}" --port "${CP:-9000}" --user "${CU:-default}" --password "$CW" -q "KILL QUERY WHERE query LIKE '%zap-job:$tag%' AND query NOT LIKE 'KILL%' ASYNC" >/dev/null 2>&1 ;;
    esac
    [ -n "$pid" ] && kill -TERM -- "-$pid" 2>/dev/null
    sleep 0.1
    [ -f "$J/out" ] || { rm -f "$J/out.part"; printf '0\n{"ok":false,"error":"query cancelled"}\n' > "$J/out"; }
    echo cancelled ;;
  exec)
    TXN=""; RB=""; [ "${3:-}" = txn ] && TXN=1; [ "${3:-}" = rollback ] && { TXN=1; RB=1; }
    t0=$(now)
    { mkdir -p "$(dirname "$AUDIT")"; audit_rotate; printf '%s\t%s\t%s\t%s\n' "$(date +%FT%T)" "$(cat "$ACTIVE" 2>/dev/null | head -1)" "$DRV" "$(grep -v '^[[:space:]]*--' "$2" | tr '\n\t' '  ' | sed 's/  */ /g' | redact)" >> "$AUDIT"; } 2>/dev/null
    sqltext=$(grep -v '^[[:space:]]*--' "$2")
    printf '%s' "$sqltext" | grep -qiE '^[[:space:]]*(create|alter|drop|rename)[[:space:]]' && rm -rf "$CACHE"
    [ -n "$TXN" ] && { [ "$DRV" = lattice ] && sqltext="BEGIN; $sqltext" || sqltext="BEGIN; $sqltext $([ -n "$RB" ] && echo ROLLBACK || echo COMMIT);"; }
    # the marker lets job_cancel find the server-side query; only engines that take comments and have a kill path get it
    case "$DRV" in postgres|mysql|clickhouse) [ -n "${ZAP_JOB_TAG:-}" ] && sqltext="/* zap-job:$ZAP_JOB_TAG */ $sqltext" ;; esac
    case "$(printf '%s' "$sqltext" | sed 's#^/\* zap-job:[^*]* \*/ ##')" in
      "@data_compare "*) a=$(printf '%s' "$sqltext" | sed 's#^.*@data_compare ##' | tr -d ';'); out=$(sh "$0" data_compare $a) ;;
      "@fanout"*) ff=$(mktemp); grep -v '^@fanout' "$2" > "$ff"; out=$(sh "$0" fanout "$ff"); rm -f "$ff" ;;
      *) out=$(sqlj "$sqltext") ;;
    esac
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
  sysobj_get) if sysobj_on; then echo on; else echo off; fi ;;
  sysobj_toggle) mkdir -p "$(dirname "$SYSF")"; if sysobj_on; then echo 0 > "$SYSF"; echo off; else echo 1 > "$SYSF"; echo on; fi; rm -rf "$CACHE" ;;
  er)
    # er DB.SCHEMA -> `T|table|col:type,...` per table (max 16) then `E|table|col|reftable|refcol`
    tparts "$2.x"; n=0
    for t in $(cat_tables "$2" | head -16); do
      cs=$(cat_columns "$2.$t" | head -14 | awk -F'|' '{ printf "%s%s:%s", (NR > 1 ? "," : ""), $1, $2 }')
      printf 'T|%s|%s\n' "$t" "$cs"
    done
    er_edges "$SC" | awk -F'|' '{ print "E|" $0 }' ;;
  names)
    # names SCHEMA-PATH: completion vocabulary = the tables of that schema and their columns, through the schema cache (one catalogue query per table the first time)
    tparts "$2.x"
    { cached tables cat_tables_f "$2" | head -60 | while IFS= read -r t; do
        [ -n "$t" ] || continue; echo "$t"; cached columns cat_columns "$2.$t" | head -40 | cut -d'|' -f1
      done; } | awk 'NF && !seen[$0]++' | head -250 ;;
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
    PINS="${ZAP_STUDIO_PINS:-$(dirname "$CONNS")/pins}"; [ -f "$PINS" ] || PINS=/dev/null
    [ -f "$CONNS" ] && awk -F'|' -v a="$an" 'NR == FNR { p[$0] = 1; next } { printf "%s|%s|%s|%s|%s|%s|%s|%d|%s|%d\n", $1, $2, $3, $4, $5, $6, $8, ($1 == a), $9, ($1 in p) }' "$PINS" "$CONNS" ;;
  conn_dup)
    # conn_dup NAME: copy a saved connection (password included) as NAME_copy, NAME_copy2, ...
    [ -f "$CONNS" ] || { echo "no saved connections"; exit 0; }
    old=$(awk -F'|' -v n="$2" '$1 == n { print; exit }' "$CONNS"); [ -n "$old" ] || { echo "no such connection: $2"; exit 0; }
    nn="$2_copy"; i=2; while grep -q "^$nn|" "$CONNS"; do nn="$2_copy$i"; i=$((i + 1)); done
    printf '%s\n' "$old" | awk -F'|' -v OFS='|' -v n="$nn" '{ $1 = n; print }' >> "$CONNS"; chmod 600 "$CONNS"; echo "$nn" ;;
  conn_pin)
    # conn_pin NAME: toggle the pin (fan-out target); pins live next to the connections file
    PINS="${ZAP_STUDIO_PINS:-$(dirname "$CONNS")/pins}"; touch "$PINS"
    if grep -qxF -- "$2" "$PINS"; then grep -vxF -- "$2" "$PINS" > "$PINS.new"; mv "$PINS.new" "$PINS"; echo "unpinned $2"; else printf '%s\n' "$2" >> "$PINS"; echo "pinned $2"; fi ;;
  fanout)
    # fanout FILE: run the SQL in FILE on every pinned connection, one summary row per connection
    PINS="${ZAP_STUDIO_PINS:-$(dirname "$CONNS")/pins}"
    [ -s "$PINS" ] || { errj "pin at least one connection (Pin in the connection dialog) for fan-out"; exit 0; }
    rows=""; af=$(mktemp)
    while IFS= read -r nm; do
      [ -n "$nm" ] || continue; printf '%s\n' "$nm" > "$af"
      t0=$(date +%s%N); o=$(ZAP_STUDIO_ACTIVE="$af" sh "$0" exec "$2" 2>&1); ms=$(( ($(date +%s%N) - t0) / 1000000 ))
      st=$(printf '%s' "$o" | jq -r 'if .ok == false then "error: " + ((.error // .message // "failed") | tostring | .[0:90]) else "ok" end' 2>/dev/null || echo "error: $(printf '%s' "$o" | head -c 80)")
      n=$(printf '%s' "$o" | jq -r '(.result.result // []) | length' 2>/dev/null || echo 0)
      dr=$(awk -F'|' -v n="$nm" '$1 == n { print $2; exit }' "$CONNS")
      rows=$(printf '%s\n{"connection":"%s","driver":"%s","status":"%s","rows":"%s","ms":"%s"}' "$rows" "$nm" "${dr:-lattice}" "$(printf '%s' "$st" | sed 's/"/\\"/g')" "$n" "$ms")
    done < "$PINS"
    rm -f "$af"; printf '%s\n' "$rows" | jq -cs '.' | wrapj ;;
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
    if [ "$DRV" = lattice ]; then intent --kind chat.ping; else sqlj "$(pingq)"; fi ;;
  conn_use)
    mkdir -p "$(dirname "$ACTIVE")"
    if [ "$2" = "-" ]; then rm -f "$ACTIVE"; else printf '%s\n' "$2" > "$ACTIVE"; fi ;;
  *) echo "usage: lattice.sh ping|status|exec FILE|order SQL OUT|grid RAW [ORD [CTL]]|hist_add FILE|hist_list|pretty FILE|dbs|schemas DB|tables DB.SCHEMA|columns DB.SCHEMA.TABLE" >&2; exit 2 ;;
esac
exit 0
exit 0
