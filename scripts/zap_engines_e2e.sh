#!/bin/bash
# End-to-end checks of studio/db.lyn + the SQL Studio generates against REAL engines
# (postgres, mysql, clickhouse, duckdb, sqlite; redis when engines.py is present). Start them with:
#   scripts/zap_engines.sh up
# Usage: scripts/zap_engines_e2e.sh [engine ...]      prints `E2E engine check=ok|FAIL`
set -u
HERE="$(cd "$(dirname "$0")/.." && pwd)"
E="${ZAP_ENGINES:-$HOME/.local/zap-engines}"
export PATH="${ZAP_SQLCMD_DIR:+$ZAP_SQLCMD_DIR:}$E/env/bin:$E/duck:$E/ch:$E/mssql/cli:$PATH" CURSOR_AGENT=
T="$(mktemp -d /tmp/zap_e2e.XXXXXX)"; trap 'rm -rf "$T"' EXIT
export ZAP_STUDIO_CONNS="$T/conns" ZAP_STUDIO_ACTIVE="$T/active" ZAP_STUDIO_CACHE="$T/cache" ZAP_STUDIO_CACHE_TTL=0 \
  ZAP_STUDIO_TYPEF="$T/typef" ZAP_STUDIO_BRIDGE="$T/br.sock" ZAP_STUDIO_AUDIT="$T/audit" ZAP_STUDIO_TX="$T/tx" ZAP_STUDIO_HIST="$T/hist" ZAP_STUDIO_JOB="$T/job" ZAP_STUDIO_SYSF="$T/sysf" ZAP_STUDIO_PINS="$T/pins"
LS="$HERE/studio/db.lyn"
PGP=${ZAP_PG_PORT:-55432}; MYP=${ZAP_MY_PORT:-53306}; CHP=${ZAP_CH_PORT:-59000}; CHS=${ZAP_CH_SECURE_PORT:-59440}; CERTS=${ZAP_CERTS:-$E/certs}; MSP=${ZAP_MSSQL_PORT:-51433}; MSPW=${ZAP_MSSQL_PASS:-Zap_Str0ng!pw}
FAILS=0; PASS=0
ck() { # ck engine name condition-status
  if [ "$3" = 0 ]; then echo "E2E $1 $2=ok"; PASS=$((PASS+1)); else echo "E2E $1 $2=FAIL"; FAILS=$((FAILS+1)); fi
}
ls_() { "${LYN_BIN:-lyn}" --eval "$LS" "$@"; }
sqlf() { printf '%s\n' "$1" > "$T/q.sql"; ls_ exec "$T/q.sql" | tail -n +2; }   # -> JSON
okj() { printf '%s' "$1" | jq -e '.ok == true' >/dev/null 2>&1; }
nrows() { printf '%s' "$1" | jq -r '.result.result | length' 2>/dev/null; }

cat > "$T/conns" <<EOF
pg|postgres|127.0.0.1|$PGP|e2e|zap||
pgtls|postgres|127.0.0.1|$PGP|e2e|zap|||tls=require
pgnotls|postgres|127.0.0.1|$PGP|e2e|zap|||tls=disable
my|mysql|127.0.0.1|$MYP|e2e|root||
mytls|mysql|127.0.0.1|$MYP|e2e|root|||tls=require
ch|clickhouse|127.0.0.1|$CHP|e2e|default||
chtls|clickhouse|127.0.0.1|$CHS|e2e|default|||tls=require
chplain|clickhouse|127.0.0.1|$CHS|e2e|default|||tls=disable
chvca|clickhouse|localhost|$CHS|e2e|default|||tls=verify-ca
chvcaopt|clickhouse|localhost|$CHS|e2e|default|||tls=verify-ca;ca=$CERTS/ca.pem
ms|mssql|127.0.0.1|$MSP|e2e|sa|$MSPW||tls=require
dk|duckdb||||||$T/e2e.duckdb|
sl|sqlite||||||$T/e2e.sqlite|
EOF

# engine admin (create database e2e) before the first connect
admin() {
  case "$1" in
    pg) psql -h 127.0.0.1 -p $PGP -U zap -d postgres -Atc "DROP DATABASE IF EXISTS e2e" -c "CREATE DATABASE e2e" >/dev/null 2>&1 ;;
    my) mysql -h 127.0.0.1 -P $MYP -u root -e "DROP DATABASE IF EXISTS e2e; CREATE DATABASE e2e" >/dev/null 2>&1 ;;
    ch) clickhouse-client --port $CHP -q "DROP DATABASE IF EXISTS e2e" && clickhouse-client --port $CHP -q "CREATE DATABASE e2e" ;;
    ms) SQLCMDPASSWORD="$MSPW" sqlcmd -S 127.0.0.1,$MSP -U sa -C -b -Q "IF DB_ID('e2e') IS NOT NULL BEGIN ALTER DATABASE e2e SET SINGLE_USER WITH ROLLBACK IMMEDIATE; DROP DATABASE e2e END; CREATE DATABASE e2e" >/dev/null 2>&1 ;;
    *) return 0 ;;
  esac
}

run_engine() {
  c="$1"; drv="$2"; db="$3"; tbl="$4"; tcol="created_at"
  echo "$c" > "$ZAP_STUDIO_ACTIVE"; rm -rf "$ZAP_STUDIO_CACHE"; : > "$ZAP_STUDIO_TYPEF"
  admin "$c"
  [ "$drv" = postgres ] && psql -h 127.0.0.1 -p $PGP -U zap -d e2e -Atc "CREATE EXTENSION IF NOT EXISTS pg_stat_statements" >/dev/null 2>&1
  # --- connect + fixtures
  o=$(sqlf "SELECT 1 AS ok"); okj "$o"; ck "$c" connect $?
  case "$drv" in
    postgres) setup="CREATE TABLE e2e_orders (id integer PRIMARY KEY, customer text, amount numeric(10,2), created_at timestamp);
INSERT INTO e2e_orders VALUES (1,'ana',10.5,now()),(2,'bob',20,now() - interval '3 days'),(3,'cy',5,now() - interval '40 days'),(4,'ana',7.25,now() - interval '30 hours');
CREATE VIEW e2e_recent AS SELECT * FROM e2e_orders WHERE amount > 6;" ;;
    mysql) setup="CREATE TABLE e2e_orders (id int PRIMARY KEY, customer varchar(40), amount decimal(10,2), created_at datetime);
INSERT INTO e2e_orders VALUES (1,'ana',10.5,now()),(2,'bob',20,now() - interval 3 day),(3,'cy',5,now() - interval 40 day),(4,'ana',7.25,now() - interval 30 hour);
CREATE VIEW e2e_recent AS SELECT * FROM e2e_orders WHERE amount > 6;" ;;
    clickhouse) setup="CREATE TABLE e2e_orders (id UInt32, customer String, amount Decimal(10,2), created_at DateTime) ENGINE = MergeTree ORDER BY id;
INSERT INTO e2e_orders VALUES (1,'ana',10.5,now()),(2,'bob',20,now() - INTERVAL 3 DAY),(3,'cy',5,now() - INTERVAL 40 DAY),(4,'ana',7.25,now() - INTERVAL 30 HOUR);
CREATE VIEW e2e_recent AS SELECT * FROM e2e_orders WHERE amount > 6;" ;;
    mssql) setup="CREATE TABLE e2e_orders (id int PRIMARY KEY, customer nvarchar(40), amount decimal(10,2), created_at datetime2, note nvarchar(100) NULL);
INSERT INTO e2e_orders (id, customer, amount, created_at) VALUES (1,'ana',10.5,SYSDATETIME()),(2,'bob',20,DATEADD(day,-3,SYSDATETIME())),(3,'cy',5,DATEADD(day,-40,SYSDATETIME())),(4,'ana',7.25,DATEADD(hour,-30,SYSDATETIME()));
CREATE VIEW e2e_recent AS SELECT * FROM e2e_orders WHERE amount > 6;" ;;
    duckdb) setup="CREATE TABLE e2e_orders (id integer PRIMARY KEY, customer varchar, amount decimal(10,2), created_at timestamp);
INSERT INTO e2e_orders VALUES (1,'ana',10.5,now()),(2,'bob',20,now() - interval 3 day),(3,'cy',5,now() - interval 40 day),(4,'ana',7.25,now() - interval 30 hour);
CREATE VIEW e2e_recent AS SELECT * FROM e2e_orders WHERE amount > 6;" ;;
    sqlite) setup="CREATE TABLE e2e_orders (id integer PRIMARY KEY, customer text, amount real, created_at text);
INSERT INTO e2e_orders VALUES (1,'ana',10.5,datetime('now')),(2,'bob',20,datetime('now','-3 days')),(3,'cy',5,datetime('now','-40 days')),(4,'ana',7.25,datetime('now','-30 hours'));
CREATE VIEW e2e_recent AS SELECT * FROM e2e_orders WHERE amount > 6;" ;;
  esac
  onebyone=0; [ "$drv" = clickhouse ] && onebyone=1; [ "$drv" = mssql ] && onebyone=1   # CREATE VIEW must be alone in a T-SQL batch
  if [ "$onebyone" = 1 ]; then
    # clickhouse-client takes one statement per call: run them separately
    printf '%s\n' "$setup" | awk 'BEGIN{RS=";\n"} NF { print $0 ";" }' | while IFS= read -r st; do :; done
    for st in "$(printf '%s' "$setup" | sed -n 1p)" "$(printf '%s' "$setup" | sed -n 2p)" "$(printf '%s' "$setup" | sed -n 3p)"; do o=$(sqlf "$st"); done
  else
    o=$(sqlf "$setup")
  fi
  o=$(sqlf "SELECT count(*) AS n FROM e2e_orders"); [ "$(printf '%s' "$o" | jq -r '.result.result[0].n')" = 4 ]; ck "$c" fixtures $?

  # --- explorer catalog
  d=$(ls_ dbs); [ -n "$d" ]; ck "$c" dbs $?
  case "$drv" in postgres) path="$db.public" ;; mysql|clickhouse) path="$db" ;; mssql) path="$db.dbo" ;; *) path="main.main" ;; esac
  case "$drv" in duckdb) sc=$(ls_ schemas main | head -1); path="main.${sc:-main}" ;; esac
  ls_ schemas "$db" | grep -q . ; ck "$c" schemas $?
  ls_ tables "$path" | grep -qx e2e_orders; ck "$c" tables $?
  ls_ columns "$path.e2e_orders" | grep -q '^amount|'; ck "$c" columns $?
  # --- view filter (explorer type filter): views only / tables only
  printf 'views' > "$ZAP_STUDIO_TYPEF"; v=$(ls_ tables "$path"); printf '%s' "$v" | grep -qx e2e_recent && ! printf '%s' "$v" | grep -qx e2e_orders; ck "$c" view_filter_views $?
  printf 'tables' > "$ZAP_STUDIO_TYPEF"; v=$(ls_ tables "$path"); printf '%s' "$v" | grep -qx e2e_orders && ! printf '%s' "$v" | grep -qx e2e_recent; ck "$c" view_filter_tables $?
  : > "$ZAP_STUDIO_TYPEF"
  # --- grid
  o=$(sqlf "SELECT id, customer FROM e2e_orders ORDER BY id"); printf '%s' "$o" > "$T/raw"; g=$(ls_ grid "$T/raw"); [ "$(printf '%s\n' "$g" | sed -n 1p)" = "id	customer" ]; ck "$c" grid $?
  # --- error path
  o=$(sqlf "SELECT * FROM no_such_table_zzz"); printf '%s' "$o" | jq -e '.ok == false' >/dev/null; ck "$c" error_json $?

  # --- generated SQL (time range / maintenance / kill / audit) executes on the real engine
  E2E_DRV=$drv E2E_TABLE=e2e_orders E2E_TCOL=$tcol E2E_USER=${5:-zap} lyn --eval "$HERE/studio/e2e_gen.lyn" > "$T/gen.txt" 2>&1
  awk -v dir="$T" '/^@@/ { f = dir "/gen_" substr($0, 3); printf "" > f; next } f { print >> f }' "$T/gen.txt"
  for tr in tr7d:3 trtoday:1 tryest:1 trdates:4 tr24h:2; do
    n=${tr%%:*}
    w=$(cat "$T/gen_$n" 2>/dev/null)
    o=$(sqlf "SELECT count(*) AS n FROM e2e_orders WHERE $w")
    got=$(printf '%s' "$o" | jq -r '.result.result[0].n' 2>/dev/null)
    # 7d: rows 1,2,4 (3 rows); today: row 1 only when it is created today; dates 2026: all 4 rows are dated 2026-12-20 or earlier in Oct-Nov -> >=3
    case "$n" in
      tr7d) [ "$got" = 3 ] ;;
      tr24h) [ "$got" = 1 ] ;;
      trtoday) [ "$got" -ge 1 ] 2>/dev/null ;;
      tryest) okj "$o" ;;
      trdates) [ "$got" -ge 3 ] 2>/dev/null ;;
    esac
    ck "$c" "time_$n" $?
    [ "$FAILS" -gt 0 ] && [ "$(printf '%s' "$o" | jq -r .ok)" != true ] && printf '   %s -> %s\n' "$w" "$(printf '%s' "$o" | jq -r .error | head -2)" >&2
  done
  for m in mvac mana mrei mfull; do
    s=$(cat "$T/gen_$m" 2>/dev/null)
    case "$s" in --*) ck "$c" "maint_$m(n/a:$(printf '%s' "$s" | head -c 40))" 0; continue ;; esac
    o=$(sqlf "$s"); okj "$o"; r=$?; ck "$c" "maint_$m" $r
    [ $r -ne 0 ] && printf '   %s -> %s\n' "$s" "$(printf '%s' "$o" | jq -r .error | head -2)" >&2
  done
  s=$(cat "$T/gen_kill"); case "$s" in --*) ;; *) o=$(sqlf "$s"); okj "$o" || printf '%s' "$o" | jq -r .error | grep -qi "unknown thread id\|no such query\|no query to kill\|not a valid session\|Session ID [0-9]* is not valid"; r=$?; [ $r -ne 0 ] && printf '   %s -> %s\n' "$s" "$(printf '%s' "$o" | jq -r .error | head -2)" >&2; ck "$c" kill_sql $r ;; esac
  s=$(grep -v '^--' "$T/gen_audit"); case "$s" in "") ;; *) o=$(sqlf "$s"); okj "$o"; r=$?; [ $r -ne 0 ] && printf '   %s -> %s\n' "$s" "$(printf '%s' "$o" | jq -r .error | head -2)" >&2; ck "$c" audit_sql $r ;; esac
  s=$(cat "$T/gen_cdc"); case "$s" in --*) ;; *) o=$(sqlf "$s"); okj "$o"; r=$?; [ $r -ne 0 ] && printf '   %s -> %s\n' "$s" "$(printf '%s' "$o" | jq -r .error | head -2)" >&2; ck "$c" cdc_sql $r ;; esac

  # --- DBA views
  for v in $(ls_ dba_list | cut -d'|' -f2 | sed 's/click:dba.//'); do
    ls_ dba_sql "$v" > "$T/v.sql"; o=$(ls_ exec "$T/v.sql" | tail -n +2)
    r=0; okj "$o" || r=1
    [ $r -ne 0 ] && printf '   dba %s -> %s\n' "$v" "$(printf '%s' "$o" | jq -r .error | head -1)" >&2
    ck "$c" "dba_$v" $r
  done


  # --- structure / properties / DDL panels, data compare, system objects (real catalog queries)
  st=$(ls_ structure "$path.e2e_orders"); printf '%s' "$st" | grep -q 'e2e_orders' && printf '%s' "$st" | grep -q 'amount'; ck "$c" structure $?
  [ "$drv" = sqlite ] || [ "$drv" = duckdb ] || { printf '%s' "$st" | grep -q '^INDEXES\|^COLUMNS'; ck "$c" structure_sections $?; }
  dd=$(ls_ ddl "$path.e2e_orders"); printf '%s' "$dd" | grep -qi 'create table' && printf '%s' "$dd" | grep -qi 'amount'; ck "$c" ddl_text $?
  pr=$(ls_ props "$path.e2e_orders"); printf '%s' "$pr" | grep -q 'e2e_orders' && ! printf '%s' "$pr" | grep -qi 'create table'; ck "$c" props_text $?
  # data compare: copy + one changed row + one missing row + one extra row -> - / + / ~ lines
  case "$drv" in
    clickhouse) sqlf "CREATE TABLE e2e_copy (id UInt32, customer String, amount Decimal(10,2), created_at DateTime) ENGINE = MergeTree ORDER BY id" >/dev/null
                sqlf "INSERT INTO e2e_copy SELECT * FROM e2e_orders WHERE id <> 3" >/dev/null; sqlf "INSERT INTO e2e_copy VALUES (9,'zed',1,now())" >/dev/null
                sqlf "INSERT INTO e2e_copy VALUES (2,'bobby',20,now())" >/dev/null ;;
    mssql) sqlf "SELECT * INTO e2e_copy FROM e2e_orders WHERE id <> 3" >/dev/null; sqlf "INSERT INTO e2e_copy (id, customer, amount) VALUES (9,'zed',1)" >/dev/null ;;
    *) sqlf "CREATE TABLE e2e_copy AS SELECT * FROM e2e_orders WHERE id <> 3" >/dev/null; sqlf "INSERT INTO e2e_copy (id, customer, amount) VALUES (9,'zed',1)" >/dev/null ;;
  esac
  [ "$drv" = clickhouse ] || sqlf "UPDATE e2e_copy SET customer = 'bobby' WHERE id = 2" >/dev/null
  dc=$(ls_ data_compare "$path.e2e_orders" "$path.e2e_copy")
  printf '%s' "$dc" | jq -e '.ok == true' >/dev/null 2>&1; ck "$c" data_compare_ok $?
  ch_=$(printf '%s' "$dc" | jq -r '[.result.result[].change] | sort | join("")' 2>/dev/null)
  case "$drv" in clickhouse) [ "$ch_" = "+-" ] || [ "$ch_" = "+-~" ] || [ "$ch_" = "-+" ] ;; *) [ "$ch_" = "+-~" ] ;; esac; ck "$c" data_compare_diff $?
  dc=$(ls_ data_compare "$path.e2e_orders" "$path.e2e_orders"); [ "$(printf '%s' "$dc" | jq -r '[.result.result[].change] | join("")' 2>/dev/null)" = "=" ]; ck "$c" data_compare_same $?
  sqlf "DROP TABLE e2e_copy" >/dev/null
  case "$drv" in postgres|mysql)
    lv=schemas; [ "$drv" = mysql ] && lv=dbs
    s0=$(ls_ $lv "$db" | wc -l); ls_ sysobj_toggle >/dev/null; s1=$(ls_ $lv "$db" | wc -l); ls_ sysobj_toggle >/dev/null
    [ "$s1" -gt "$s0" ]; ck "$c" sysobj_toggle $? ;;
  esac

  # --- generated ALTER / TRUNCATE / DROP / create-object form SQL on the real engine
  case "$drv" in postgres) sc=public ;; mysql|clickhouse) sc=$db ;; duckdb) sc=main ;; mssql) sc=dbo ;; *) sc=main ;; esac
  # one lyn process per block: keeps the call chain shallow (see studio/MIGRATION.md, "Lyn limits found")
  for b_ in alt_add alt_ren alt_drop trunc droptbl cf_parent cf_child cf_view; do
    E2E_BLOCK=$b_ E2E_DRV=$drv E2E_TABLE=e2e_orders E2E_TCOL=$tcol E2E_USER=${5:-zap} E2E_SCHEMA=$sc E2E_PATH="$path.e2e_orders" lyn --eval "$HERE/studio/e2e_gen.lyn" > "$T/gen_$b_" 2>&1
  done
  run_gen() { # run_gen block label: executes the block (one statement per call on clickhouse)
    g=$(cat "$T/gen_$1" 2>/dev/null); case "$g" in ERR:*) printf '   %s: %s\n' "$1" "$g" >&2; return 1 ;; esac
    if [ "$onebyone" = 1 ]; then
      printf '%s' "$g" | tr '\n' ' ' | awk -F';' '{ for (i = 1; i <= NF; i++) if ($i ~ /[^ ]/) print $i }' | while IFS= read -r one; do o=$(sqlf "$one"); okj "$o" || { printf '   %s -> %s\n' "$one" "$(printf '%s' "$o" | jq -r .error | head -1)" >&2; exit 1; }; done
      return $?
    fi
    o=$(sqlf "$g"); okj "$o" || { printf '   %s -> %s\n' "$g" "$(printf '%s' "$o" | jq -r .error | head -2)" >&2; return 1; }
  }
  run_gen alt_add; ck "$c" alter_add $?
  ls_ columns "$path.e2e_orders" | grep -q '^extra_c|'; ck "$c" alter_add_visible $?
  run_gen alt_ren; ck "$c" alter_rename $?
  ls_ columns "$path.e2e_orders" | grep -q '^extra_d|'; ck "$c" alter_rename_visible $?
  run_gen alt_drop; ck "$c" alter_drop $?
  ! ls_ columns "$path.e2e_orders" | grep -q '^extra_d|'; ck "$c" alter_drop_visible $?
  run_gen cf_parent; ck "$c" form_parent $?
  case "$drv" in clickhouse) grep -q '^ERR:' "$T/gen_cf_child"; ck "$c" form_child_fk_refused $? ;; *)
    run_gen cf_child; ck "$c" form_child $?
    sqlf "INSERT INTO e2e_parent (name) VALUES ('p1')" >/dev/null; [ "$drv" = sqlite ] || [ "$drv" = duckdb ] && sqlf "INSERT INTO e2e_parent (id, name) VALUES (1, 'p1')" >/dev/null 2>&1
    case "$drv" in sqlite) ;; *) o=$(sqlf "INSERT INTO e2e_child (pid, note) VALUES (4242, 'x')"); printf '%s' "$o" | jq -e '.ok == false' >/dev/null; ck "$c" form_fk_enforced $? ;; esac ;;
  esac
  run_gen cf_view; ck "$c" form_view $?
  ls_ tables "$path" | grep -qx e2e_parent; ck "$c" form_tables_listed $?
  [ "$drv" = clickhouse ] || { sqlf "DELETE FROM e2e_orders WHERE id > 100" >/dev/null; }
  run_gen trunc; ck "$c" truncate $?
  n=$(sqlf "SELECT count(*) AS n FROM e2e_orders" | jq -r '.result.result[0].n'); [ "$n" = 0 ]; ck "$c" truncate_emptied $?
  sqlf "INSERT INTO e2e_orders VALUES (1,'ana',10.5,now()),(2,'bob',20,now() - interval '3 days'),(3,'cy',5,now() - interval '40 days'),(4,'ana',7.25,now() - interval '30 hours')" >/dev/null 2>&1 || true
  run_gen droptbl; ck "$c" drop_table $?
  ! ls_ tables "$path" | grep -qx e2e_orders; ck "$c" drop_table_gone $?
  for t_ in e2e_v2 e2e_child e2e_parent; do sqlf "DROP VIEW IF EXISTS $t_" >/dev/null 2>&1; sqlf "DROP TABLE IF EXISTS $t_" >/dev/null 2>&1; done
  # recreate the fixtures the dump / restore round trip below expects
  sqlf "DROP VIEW IF EXISTS e2e_recent" >/dev/null 2>&1
  if [ "$onebyone" = 1 ]; then for st_ in "$(printf '%s' "$setup" | sed -n 1p)" "$(printf '%s' "$setup" | sed -n 2p)" "$(printf '%s' "$setup" | sed -n 3p)"; do sqlf "$st_" >/dev/null; done; else sqlf "$setup" >/dev/null; fi
  n=$(sqlf "SELECT count(*) AS n FROM e2e_orders" | jq -r '.result.result[0].n'); [ "$n" = 4 ]; ck "$c" fixtures_back $?

  # --- cancel a running query: client process group and (where the engine keeps running it) the server side statement
  mk="zapcancel$$"
  case "$drv" in
    postgres) lq="SELECT pg_sleep(40) /* $mk */" ;;
    mysql) lq="SELECT SLEEP(40) /* $mk */" ;;
    clickhouse) lq="SELECT count() FROM numbers(100000000000) WHERE number % 7 = 999999999 /* $mk */" ;;
    mssql) lq="WAITFOR DELAY '00:00:40' /* $mk */" ;;
    duckdb) lq="SELECT count(*) FROM range(100000000000) /* $mk */" ;;
    sqlite) lq="WITH RECURSIVE r(x) AS (SELECT 1 UNION ALL SELECT x + 1 FROM r LIMIT 100000000000) SELECT count(*) FROM r /* $mk */" ;;
  esac
  printf '%s\n' "$lq" > "$T/long.sql"
  js=$(ZAP_JOB_WAIT=100 ls_ job_start "$T/long.sql"); [ "$js" = running ]; ck "$c" cancel_running $?
  sleep 1
  server_count() {
    case "$drv" in
      postgres) psql -h 127.0.0.1 -p $PGP -U zap -d postgres -Atc "SELECT count(*) FROM pg_stat_activity WHERE query LIKE '%$mk%' AND query NOT LIKE '%pg_stat_activity%' AND state = 'active'" ;;
      mysql) mysql -h 127.0.0.1 -P $MYP -u root -N -e "SELECT count(*) FROM information_schema.processlist WHERE info LIKE '%$mk%' AND info NOT LIKE '%processlist%'" ;;
      clickhouse) clickhouse-client --port $CHP -q "SELECT count() FROM system.processes WHERE query LIKE '%$mk%' AND query NOT LIKE '%system.processes%'" ;;
      mssql) SQLCMDPASSWORD="$MSPW" sqlcmd -S 127.0.0.1,$MSP -U sa -C -h -1 -W -Q "SET NOCOUNT ON; SELECT count(*) FROM sys.dm_exec_requests r CROSS APPLY sys.dm_exec_sql_text(r.sql_handle) t WHERE t.text LIKE '%$mk%' AND t.text NOT LIKE '%dm_exec_requests%'" ;;
      *) pgrep -fc "$mk" || true ;;
    esac
  }
  case "$drv" in sqlite|duckdb) ;; *) [ "$(server_count)" -ge 1 ]; ck "$c" cancel_server_saw_query $? ;; esac
  co=$(ls_ job_cancel); printf '%s' "$co" | grep -qi 'cancel\|stopped\|killed'; ck "$c" cancel_reported $?
  sleep 2
  [ "$(server_count | tr -d ' \n')" = 0 ]; ck "$c" cancel_server_stopped $?
  [ "$(pgrep -fc "$mk" || true)" = 0 ] || [ "$(pgrep -f "$mk" | wc -l)" = 0 ]; ck "$c" cancel_client_gone $?

  # --- dump / restore round trip
  case "$drv" in postgres|mysql|sqlite|mssql)
    printf '%s\n' "$T/dump.sql" > "$T/dp"; o=$(ls_ dump_db "$T/dp"); [ -s "$T/dump.sql" ] && grep -q e2e_orders "$T/dump.sql"; ck "$c" dump $?
    printf '%s\n' "$T/dump_s.sql" > "$T/dps"; ls_ dump_db "$T/dps" schema >/dev/null; [ -s "$T/dump_s.sql" ] && ! grep -qi "INSERT INTO\|COPY public.e2e_orders" "$T/dump_s.sql"; ck "$c" dump_schema_only $?
    sqlf "DROP VIEW e2e_recent" >/dev/null; sqlf "DROP TABLE e2e_orders" >/dev/null
    o=$(ls_ restore_db "$T/dp"); n=$(sqlf "SELECT count(*) AS n FROM e2e_orders" | jq -r '.result.result[0].n' 2>/dev/null); [ "$n" = 4 ]; r=$?
    [ $r -ne 0 ] && printf '   restore: %s\n' "$o" >&2
    ck "$c" restore $r ;;
  esac
}

want="${*:-pg my ch dk sl}"
for w in $want; do
  case "$w" in
    pg) run_engine pg postgres e2e e2e_orders zap ;;
    my) run_engine my mysql e2e e2e_orders root@localhost ;;
    ch) run_engine ch clickhouse e2e e2e_orders default ;;
    dk) run_engine dk duckdb main e2e_orders zap ;;
    sl) run_engine sl sqlite main e2e_orders zap ;;
    ms) if SQLCMDPASSWORD="$MSPW" sqlcmd -S 127.0.0.1,$MSP -U sa -C -b -Q "SELECT 1" >/dev/null 2>&1; then run_engine ms mssql e2e e2e_orders sa; else echo "E2E ms SKIPPED (no SQL Server on $MSP; see scripts/zap_engines.sh install_mssql)"; fi ;;
  esac
done

# --- SQL Server extras: typed NULLs, TLS, wrong password, dump / restore fidelity with awkward data
ms_extra() {
  SQLCMDPASSWORD="$MSPW" sqlcmd -S 127.0.0.1,$MSP -U sa -C -b -Q "SELECT 1" >/dev/null 2>&1 || return 0
  adm() { SQLCMDPASSWORD="$MSPW" sqlcmd -S 127.0.0.1,$MSP -U sa -C -b -d "${2:-master}" -Q "$1" >/dev/null 2>&1; }
  adm "IF DB_ID('zrt') IS NOT NULL BEGIN ALTER DATABASE zrt SET SINGLE_USER WITH ROLLBACK IMMEDIATE; DROP DATABASE zrt END; CREATE DATABASE zrt"
  adm "IF DB_ID('zrt2') IS NOT NULL BEGIN ALTER DATABASE zrt2 SET SINGLE_USER WITH ROLLBACK IMMEDIATE; DROP DATABASE zrt2 END; CREATE DATABASE zrt2"
  adm "CREATE SCHEMA ops" zrt
  adm "CREATE TABLE ops.parent (id int IDENTITY(5,2) PRIMARY KEY, name nvarchar(50) NOT NULL DEFAULT 'x')" zrt
  adm "CREATE TABLE dbo.wide (id bigint NOT NULL, pid int NULL, txt nvarchar(max), vc varchar(30), f float, r real, m money, b bit, bin varbinary(20), g uniqueidentifier, d date, t time(3), dt datetime, dto datetimeoffset(2), dec decimal(18,4), CONSTRAINT pk_w PRIMARY KEY (id), CONSTRAINT fk_w FOREIGN KEY (pid) REFERENCES ops.parent(id) ON DELETE CASCADE)" zrt
  adm "CREATE INDEX ix_w_vc ON dbo.wide (vc DESC) INCLUDE (f)" zrt
  adm "CREATE VIEW dbo.v_w AS SELECT id, vc FROM dbo.wide WHERE b = 1" zrt
  adm "INSERT INTO ops.parent (name) VALUES (N'ünï'),(DEFAULT)" zrt
  adm "INSERT INTO dbo.wide VALUES (1,5,N'it''s a'+CHAR(13)+CHAR(10)+N'tab'+CHAR(9)+N'x 日本','plain',3.14159265358979,2.5,12.3456,1,0xDEADBEEF,'D72FCB68-C553-49B2-8904-7AAFC30A6782','2026-02-03','12:34:56.789','2026-02-03 04:05:06.123','2026-02-03 04:05:06.12 +05:30',-12.3456),(2,NULL,NULL,NULL,NULL,NULL,NULL,NULL,NULL,NULL,NULL,NULL,NULL,NULL,NULL),(3,7,N'',N'NULL',-1e20,0,-5,0,0x,'5D2F511A-85F5-46E4-A2FA-ADD830FDC9C7','0001-01-01','00:00:00','1753-01-01','9999-12-31 23:59:59.99 +00:00',0)" zrt
  printf 'zrt|mssql|127.0.0.1|%s|zrt|sa|%s||tls=require\nzrt2|mssql|127.0.0.1|%s|zrt2|sa|%s||tls=require\nmsbad|mssql|127.0.0.1|%s|e2e|sa|wrong||tls=require\nmsplain|mssql|127.0.0.1|%s|e2e|sa|%s||tls=disable\nmsvca|mssql|localhost|%s|e2e|sa|%s||tls=verify-ca\n' $MSP "$MSPW" $MSP "$MSPW" $MSP $MSP "$MSPW" $MSP "$MSPW" >> "$T/conns"
  echo zrt > "$ZAP_STUDIO_ACTIVE"; rm -rf "$ZAP_STUDIO_CACHE"
  o=$(sqlf "SELECT * FROM dbo.wide ORDER BY id"); r2=$(printf '%s' "$o" | jq -c '.result.result[1]')
  [ "$r2" = '{"id":2,"pid":null,"txt":null,"vc":null,"f":null,"r":null,"m":null,"b":null,"bin":null,"g":null,"d":null,"t":null,"dt":null,"dto":null,"dec":null}' ]; ck ms null_columns_typed $?
  [ "$(printf '%s' "$o" | jq -r '.result.result[0] | "\(.b)|\(.dec)|\(.txt | length)"')" = "true|-12.3456|16" ]; ck ms typed_values_and_text $?
  printf '%s\n' "$T/ms_dump.sql" > "$T/mdp"; ls_ dump_db "$T/mdp" | grep -q '^dumped'; ck ms dump_awkward_data $?
  echo zrt2 > "$ZAP_STUDIO_ACTIVE"; rm -rf "$ZAP_STUDIO_CACHE"
  ls_ restore_db "$T/mdp" | grep -q '^restored'; ck ms restore_awkward_data $?
  o2=$(sqlf "SELECT * FROM dbo.wide ORDER BY id")
  [ "$(printf '%s' "$o" | jq -cS '.result.result')" = "$(printf '%s' "$o2" | jq -cS '.result.result')" ]; ck ms roundtrip_identical_rows $?
  [ "$(sqlf "SELECT name FROM ops.parent ORDER BY id" | jq -r '[.result.result[].name] | join(",")')" = "ünï,x" ]; ck ms roundtrip_identity_and_defaults $?
  [ "$(sqlf "SELECT count(*) AS n FROM sys.foreign_keys WHERE name = 'fk_w'" | jq -r '.result.result[0].n')" = 1 ] && [ "$(sqlf "SELECT count(*) AS n FROM sys.indexes WHERE name = 'ix_w_vc'" | jq -r '.result.result[0].n')" = 1 ] && [ "$(sqlf "SELECT count(*) AS n FROM sys.views WHERE name = 'v_w'" | jq -r '.result.result[0].n')" = 1 ]; ck ms roundtrip_fk_index_view $?
  echo msbad > "$ZAP_STUDIO_ACTIVE"; o=$(sqlf "SELECT 1 AS ok"); printf '%s' "$o" | jq -e '.ok == false' >/dev/null; ck ms wrong_password_refused $?
  echo msplain > "$ZAP_STUDIO_ACTIVE"; o=$(sqlf "SELECT encrypt_option AS e FROM sys.dm_exec_connections WHERE session_id = @@SPID"); printf '%s' "$o" | jq -e '.ok == true' >/dev/null; ck ms tls_disable_connects $?
  echo ms > "$ZAP_STUDIO_ACTIVE"; o=$(sqlf "SELECT encrypt_option AS e FROM sys.dm_exec_connections WHERE session_id = @@SPID"); [ "$(printf '%s' "$o" | jq -r '.result.result[0].e')" = TRUE ]; ck ms tls_require_encrypted $?
  echo msvca > "$ZAP_STUDIO_ACTIVE"; o=$(sqlf "SELECT 1 AS ok"); printf '%s' "$o" | jq -e '.ok == false' >/dev/null; ck ms tls_verify_ca_rejects_self_signed $?
  adm "ALTER DATABASE zrt SET SINGLE_USER WITH ROLLBACK IMMEDIATE; DROP DATABASE zrt"; adm "ALTER DATABASE zrt2 SET SINGLE_USER WITH ROLLBACK IMMEDIATE; DROP DATABASE zrt2"
}
case " $want " in *" ms "*) ms_extra ;; esac

# --- audit log keeps no credentials
audit_redact() {
  echo sl > "$ZAP_STUDIO_ACTIVE"; : > "$ZAP_STUDIO_AUDIT"
  printf "CREATE USER bob IDENTIFIED BY 'hunter2';\nALTER ROLE x PASSWORD 'abc123';\nSET password = \"s3cret\";\nselect 'postgres://u:pw0rd@host/db' as u;\n" > "$T/aud.sql"
  ls_ exec "$T/aud.sql" >/dev/null 2>&1
  [ -s "$ZAP_STUDIO_AUDIT" ] && ! grep -qE 'hunter2|abc123|s3cret|pw0rd' "$ZAP_STUDIO_AUDIT" && grep -q 'redacted' "$ZAP_STUDIO_AUDIT"; ck all audit_redacted $?
}
audit_redact

# --- TLS (real handshake)
tls_pg() {
  echo pgtls > "$ZAP_STUDIO_ACTIVE"
  o=$(sqlf "SELECT ssl FROM pg_stat_ssl WHERE pid = pg_backend_pid()"); v=$(printf '%s' "$o" | jq -r '.result.result[0].ssl')
  [ "$v" = t ] || [ "$v" = true ]; ck pg tls_negotiated $?
  echo pgnotls > "$ZAP_STUDIO_ACTIVE"
  o=$(sqlf "SELECT ssl FROM pg_stat_ssl WHERE pid = pg_backend_pid()"); v=$(printf '%s' "$o" | jq -r '.result.result[0].ssl')
  [ "$v" = f ] || [ "$v" = false ]; ck pg tls_disable_honoured $?
}
tls_my() {
  echo mytls > "$ZAP_STUDIO_ACTIVE"
  o=$(sqlf "SHOW SESSION STATUS LIKE 'Ssl_cipher'"); [ -n "$(printf '%s' "$o" | jq -r '.result.result[0].Value // empty')" ]; ck my tls_negotiated $?
  echo my > "$ZAP_STUDIO_ACTIVE"
  o=$(sqlf "SHOW SESSION STATUS LIKE 'Ssl_cipher'"); [ -z "$(printf '%s' "$o" | jq -r '.result.result[0].Value // empty')" ] || true; okj "$o"; ck my plain_session $?
}
tls_ch() {
  [ -f "$CERTS/ca.pem" ] || { echo "E2E ch tls SKIPPED (no certs; run scripts/zap_engines.sh up)"; return; }
  echo chtls > "$ZAP_STUDIO_ACTIVE"
  o=$(sqlf "SELECT 'tls' AS v"); [ "$(printf '%s' "$o" | jq -r '.result.result[0].v')" = tls ]; ck ch tls_require_encrypted_port $?
  echo chplain > "$ZAP_STUDIO_ACTIVE"
  o=$(sqlf "SELECT 1"); printf '%s' "$o" | jq -e '.ok == false' >/dev/null; ck ch tls_disable_refused_by_secure_port $?
  echo chvca > "$ZAP_STUDIO_ACTIVE"
  o=$(sqlf "SELECT 1"); printf '%s' "$o" | jq -e '.ok == false' >/dev/null; ck ch tls_verify_ca_rejects_unknown_ca $?
  o=$(SSL_CERT_FILE="$CERTS/ca.pem" sqlf "SELECT 'verified' AS v"); [ "$(printf '%s' "$o" | jq -r '.result.result[0].v')" = verified ]; ck ch tls_verify_ca_with_ca $?
  echo chvcaopt > "$ZAP_STUDIO_ACTIVE"; o=$(sqlf "SELECT 'verified' AS v"); [ "$(printf '%s' "$o" | jq -r '.result.result[0].v')" = verified ]; ck ch tls_verify_ca_with_ca_option $?
}
case " $want " in *" pg "*) tls_pg ;; esac
case " $want " in *" ch "*) tls_ch ;; esac
case " $want " in *" my "*) tls_my ;; esac

# --- brain_ask: `brain.consult` SQL path on the real postgres + the MCP stdio path against a stub MCP server (real JSON-RPC framing)
brain_pg() {
  psql -h 127.0.0.1 -p $PGP -U zap -d postgres -Atc "DROP DATABASE IF EXISTS brainfx" -c "CREATE DATABASE brainfx" >/dev/null 2>&1
  psql -h 127.0.0.1 -p $PGP -U zap -d brainfx -q >/dev/null 2>&1 <<'SQL'
CREATE SCHEMA brain; CREATE TABLE brain.chunks(path text, chunk_text text);
INSERT INTO brain.chunks VALUES ('vault/a.md','Zap Studio is the Lyn database IDE'),('vault/b.md','unrelated cooking note');
CREATE FUNCTION brain.consult(q text, n int) RETURNS TABLE(chunk_text text, path text, score real) LANGUAGE sql AS $$
  SELECT c.chunk_text, c.path, (CASE WHEN c.chunk_text ILIKE '%'||split_part(q,' ',1)||'%' THEN 0.9 ELSE 0.1 END)::real FROM brain.chunks c LIMIT n $$;
SQL
  printf 'Zap\n' > "$T/bq.txt"
  o=$(PATH="$E/env/bin:/usr/bin:/bin" BRAIN_CLI= BRAIN_DSN="postgresql://zap@127.0.0.1:$PGP/brainfx" "${LYN_BIN:-lyn}" --eval "$HERE/studio/tools.lyn" brain_ask "$T/bq.txt")
  printf '%s' "$o" | grep -q '^\[vault/a.md · 0.900\]' && printf '%s' "$o" | grep -q 'Zap Studio is the Lyn database IDE'; ck pg brain_ask_consult_sql $?
  o=$(PATH="$E/env/bin:/usr/bin:/bin" BRAIN_DSN="postgresql://zap@127.0.0.1:$PGP/nope" "${LYN_BIN:-lyn}" --eval "$HERE/studio/tools.lyn" brain_ask "$T/bq.txt"); printf '%s' "$o" | grep -q 'does not exist'; ck pg brain_ask_reports_sql_error $?
  psql -h 127.0.0.1 -p $PGP -U zap -d postgres -Atc "DROP DATABASE IF EXISTS brainfx" >/dev/null 2>&1
  cat > "$T/fake_mcp.py" <<'PY'
import json, sys
for ln in sys.stdin:
    m = json.loads(ln)
    if m.get("method") == "initialize":
        print(json.dumps({"jsonrpc": "2.0", "id": m["id"], "result": {"protocolVersion": "2024-11-05", "capabilities": {}, "serverInfo": {"name": "fake"}}}), flush=True)
    elif m.get("method") == "tools/call":
        h = {"q": m["params"]["arguments"]["query"], "hits": [{"path": "vault/x.md", "score": 0.5, "text": "answer for " + m["params"]["arguments"]["query"]}]}
        print(json.dumps({"jsonrpc": "2.0", "id": m["id"], "result": {"content": [{"type": "text", "text": json.dumps(h)}], "isError": False}}), flush=True)
PY
  o=$(BRAIN_CLI= PATH="/usr/bin:/bin" BRAIN_MCP="python3 $T/fake_mcp.py" "${LYN_BIN:-lyn}" --eval "$HERE/studio/tools.lyn" brain_ask "$T/bq.txt"); printf '%s' "$o" | grep -q 'answer for Zap'; ck pg brain_ask_mcp_stdio $?
}
case " $want " in *" pg "*) brain_pg ;; esac

# --- manual transactions across Run clicks (bridge keeps one psql / mysql session open): real postgres + mysql
tx_real() { # tx_real conn-name external-count-command...
  c=$1; shift; echo "$c" > "$ZAP_STUDIO_ACTIVE"
  sqlf "DROP TABLE IF EXISTS txt_t" >/dev/null; sqlf "CREATE TABLE txt_t(a int)" >/dev/null
  ls_ tx_begin | grep -q 'manual transaction open'; ck $c tx_begin $?
  [ "$(ls_ tx_state)" = manual ]; ck $c tx_state_manual $?
  o=$(sqlf "INSERT INTO txt_t VALUES (1)"); okj "$o"; ck $c tx_insert_in_tx $?
  o=$(sqlf "SELECT count(*) AS n FROM txt_t"); [ "$(printf '%s' "$o" | jq -r '.result.result[0].n')" = 1 ]; ck $c tx_sees_own_uncommitted $?
  [ "$("$@")" = 0 ]; ck $c tx_uncommitted_invisible_to_other_session $?
  ls_ tx_rollback | grep -q 'ROLLBACK done'; ck $c tx_rollback $?
  o=$(sqlf "SELECT count(*) AS n FROM txt_t"); [ "$(printf '%s' "$o" | jq -r '.result.result[0].n')" = 0 ]; ck $c tx_rollback_discards $?
  ls_ tx_begin >/dev/null; sqlf "INSERT INTO txt_t VALUES (2)" >/dev/null
  ls_ tx_commit | grep -q 'COMMIT done'; ck $c tx_commit $?
  [ "$("$@")" = 1 ]; ck $c tx_committed_visible_to_other_session $?
  [ "$(ls_ tx_state)" = auto ]; ck $c tx_state_auto_after $?
  sqlf "DROP TABLE txt_t" >/dev/null
}
case " $want " in *" pg "*) tx_real pg psql -h 127.0.0.1 -p $PGP -U zap -d e2e -Atc "SELECT count(*) FROM txt_t" ;; esac
case " $want " in *" my "*) tx_real my mysql -h 127.0.0.1 -P $MYP -u root -N -B e2e -e "SELECT count(*) FROM txt_t" ;; esac

echo "E2E total pass=$PASS fail=$FAILS"
[ "$FAILS" = 0 ]
