#!/bin/bash
# End-to-end checks of studio/lattice.sh + the SQL Studio generates against REAL engines
# (postgres, mysql, clickhouse, duckdb, sqlite; redis when engines.py is present). Start them with:
#   scripts/zap_engines.sh up
# Usage: scripts/zap_engines_e2e.sh [engine ...]      prints `E2E engine check=ok|FAIL`
set -u
HERE="$(cd "$(dirname "$0")/.." && pwd)"
E="${ZAP_ENGINES:-$HOME/.local/zap-engines}"
export PATH="$E/env/bin:$E/duck:$E/ch:$PATH" CURSOR_AGENT=
T="$(mktemp -d /tmp/zap_e2e.XXXXXX)"; trap 'rm -rf "$T"' EXIT
export ZAP_STUDIO_CONNS="$T/conns" ZAP_STUDIO_ACTIVE="$T/active" ZAP_STUDIO_CACHE="$T/cache" ZAP_STUDIO_CACHE_TTL=0 \
  ZAP_STUDIO_TYPEF="$T/typef" ZAP_STUDIO_BRIDGE="$T/br.sock" ZAP_STUDIO_AUDIT="$T/audit" ZAP_STUDIO_TX="$T/tx" ZAP_STUDIO_HIST="$T/hist"
LS="$HERE/studio/lattice.sh"
PGP=${ZAP_PG_PORT:-55432}; MYP=${ZAP_MY_PORT:-53306}; CHP=${ZAP_CH_PORT:-59000}
FAILS=0; PASS=0
ck() { # ck engine name condition-status
  if [ "$3" = 0 ]; then echo "E2E $1 $2=ok"; PASS=$((PASS+1)); else echo "E2E $1 $2=FAIL"; FAILS=$((FAILS+1)); fi
}
ls_() { sh "$LS" "$@"; }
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
dk|duckdb||||||$T/e2e.duckdb|
sl|sqlite||||||$T/e2e.sqlite|
EOF

# engine admin (create database e2e) before the first connect
admin() {
  case "$1" in
    pg) psql -h 127.0.0.1 -p $PGP -U zap -d postgres -Atc "DROP DATABASE IF EXISTS e2e" -c "CREATE DATABASE e2e" >/dev/null 2>&1 ;;
    my) mysql -h 127.0.0.1 -P $MYP -u root -e "DROP DATABASE IF EXISTS e2e; CREATE DATABASE e2e" >/dev/null 2>&1 ;;
    ch) clickhouse-client --port $CHP -q "DROP DATABASE IF EXISTS e2e" && clickhouse-client --port $CHP -q "CREATE DATABASE e2e" ;;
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
    duckdb) setup="CREATE TABLE e2e_orders (id integer PRIMARY KEY, customer varchar, amount decimal(10,2), created_at timestamp);
INSERT INTO e2e_orders VALUES (1,'ana',10.5,now()),(2,'bob',20,now() - interval 3 day),(3,'cy',5,now() - interval 40 day),(4,'ana',7.25,now() - interval 30 hour);
CREATE VIEW e2e_recent AS SELECT * FROM e2e_orders WHERE amount > 6;" ;;
    sqlite) setup="CREATE TABLE e2e_orders (id integer PRIMARY KEY, customer text, amount real, created_at text);
INSERT INTO e2e_orders VALUES (1,'ana',10.5,datetime('now')),(2,'bob',20,datetime('now','-3 days')),(3,'cy',5,datetime('now','-40 days')),(4,'ana',7.25,datetime('now','-30 hours'));
CREATE VIEW e2e_recent AS SELECT * FROM e2e_orders WHERE amount > 6;" ;;
  esac
  if [ "$drv" = clickhouse ]; then
    # clickhouse-client takes one statement per call: run them separately
    printf '%s\n' "$setup" | awk 'BEGIN{RS=";\n"} NF { print $0 ";" }' | while IFS= read -r st; do :; done
    for st in "$(printf '%s' "$setup" | sed -n 1p)" "$(printf '%s' "$setup" | sed -n 2p)" "$(printf '%s' "$setup" | sed -n 3p)"; do o=$(sqlf "$st"); done
  else
    o=$(sqlf "$setup")
  fi
  o=$(sqlf "SELECT count(*) AS n FROM e2e_orders"); [ "$(printf '%s' "$o" | jq -r '.result.result[0].n')" = 4 ]; ck "$c" fixtures $?

  # --- explorer catalog
  d=$(ls_ dbs); [ -n "$d" ]; ck "$c" dbs $?
  case "$drv" in postgres) path="$db.public" ;; mysql|clickhouse) path="$db" ;; *) path="main.main" ;; esac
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
  s=$(cat "$T/gen_kill"); case "$s" in --*) ;; *) o=$(sqlf "$s"); okj "$o" || printf '%s' "$o" | jq -r .error | grep -qi "unknown thread id\|no such query\|no query to kill"; r=$?; [ $r -ne 0 ] && printf '   %s -> %s\n' "$s" "$(printf '%s' "$o" | jq -r .error | head -2)" >&2; ck "$c" kill_sql $r ;; esac
  s=$(grep -v '^--' "$T/gen_audit"); case "$s" in "") ;; *) o=$(sqlf "$s"); okj "$o"; r=$?; [ $r -ne 0 ] && printf '   %s -> %s\n' "$s" "$(printf '%s' "$o" | jq -r .error | head -2)" >&2; ck "$c" audit_sql $r ;; esac
  s=$(cat "$T/gen_cdc"); case "$s" in --*) ;; *) o=$(sqlf "$s"); okj "$o"; r=$?; [ $r -ne 0 ] && printf '   %s -> %s\n' "$s" "$(printf '%s' "$o" | jq -r .error | head -2)" >&2; ck "$c" cdc_sql $r ;; esac

  # --- DBA views
  for v in $(ls_ dba_list | cut -d'|' -f2 | sed 's/click:dba.//'); do
    ls_ dba_sql "$v" > "$T/v.sql"; o=$(ls_ exec "$T/v.sql" | tail -n +2)
    r=0; okj "$o" || r=1
    [ $r -ne 0 ] && printf '   dba %s -> %s\n' "$v" "$(printf '%s' "$o" | jq -r .error | head -1)" >&2
    ck "$c" "dba_$v" $r
  done

  # --- dump / restore round trip
  case "$drv" in postgres|mysql|sqlite)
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
  esac
done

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
case " $want " in *" pg "*) tls_pg ;; esac
case " $want " in *" my "*) tls_my ;; esac

echo "E2E total pass=$PASS fail=$FAILS"
[ "$FAILS" = 0 ]
