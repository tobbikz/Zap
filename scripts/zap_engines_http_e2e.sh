#!/bin/bash
# End-to-end checks of the engines.py drivers (ClickHouse HTTP, Redis, Elasticsearch, BigQuery, Snowflake, SQL Server).
#   REAL servers (scripts/zap_engines.sh up):  chhttp  = ClickHouse HTTP 58123,  redis = Redis 56379
#   MOCK servers (scripts/mock_engines.py):    elasticsearch, bigquery, snowflake  (protocol mocks: they prove Studio's HTTP code, not the services)
#   FAKE binary:                                mssql = a fake `sqlcmd` on PATH (arguments + output parsing only)
#   REAL server (zap_engines.sh up, optional): mongo = mongod 57018 without auth (skipped when it is not running)
#   NOT TESTED here:                            trino (needs a JVM), mongo with auth/TLS
# Prints `E2E engine check=ok|FAIL` and `E2E total pass=N fail=M`.
set -u
HERE="$(cd "$(dirname "$0")/.." && pwd)"
E="${ZAP_ENGINES:-$HOME/.local/zap-engines}"
export PATH="$E/env/bin:$E/duck:$E/ch:$PATH" CURSOR_AGENT=
T="$(mktemp -d /tmp/zap_http_e2e.XXXXXX)"
export ZAP_STUDIO_CONNS="$T/conns" ZAP_STUDIO_ACTIVE="$T/active" ZAP_STUDIO_CACHE="$T/cache" ZAP_STUDIO_CACHE_TTL=0 ZAP_STUDIO_TYPEF="$T/typef" \
  ZAP_STUDIO_BRIDGE="$T/br.sock" ZAP_STUDIO_AUDIT="$T/audit" ZAP_STUDIO_TX="$T/tx" ZAP_STUDIO_HIST="$T/hist" ZAP_STUDIO_JOB="$T/job" ZAP_STUDIO_SYSF="$T/sysf" \
  ZAP_STUDIO_OAUTH="$T/oauth" ZE_SQLCMD="$T/bin/sqlcmd"
LS="$HERE/studio/lattice.sh"
CHH=${ZAP_CH_HTTP_PORT:-58123}; RDP=${ZAP_REDIS_PORT:-56379}; MGP=${ZAP_MONGO_PORT:-57018}
PES=$((19200 + $$ % 500)); PBQ=$((PES + 1)); PSF=$((PES + 2))
FAILS=0; PASS=0
mp=""; trap 'kill $mp 2>/dev/null; rm -rf "$T"' EXIT
ck() { if [ "$3" = 0 ]; then echo "E2E $1 $2=ok"; PASS=$((PASS+1)); else echo "E2E $1 $2=FAIL"; FAILS=$((FAILS+1)); fi; }
ls_() { sh "$LS" "$@"; }
sqlf() { printf '%s\n' "$1" > "$T/q.sql"; ls_ exec "$T/q.sql" | tail -n +2; }
okj() { printf '%s' "$1" | jq -e '.ok == true' >/dev/null 2>&1; }
use() { echo "$1" > "$ZAP_STUDIO_ACTIVE"; rm -rf "$ZAP_STUDIO_CACHE"; }

mkdir -p "$T/bin"
printf 'BIGQUERY_ACCESS_TOKEN=bqtok\nSNOWFLAKE_TOKEN=sftok\n' > "$ZAP_STUDIO_OAUTH"; chmod 600 "$ZAP_STUDIO_OAUTH"
cat > "$T/conns" <<EOF
chh|chhttp|127.0.0.1|$CHH|httpe2e|default||
rd|redis|127.0.0.1|$RDP|||||
es|elasticsearch|127.0.0.1|$PES||elastic|secret||
esbad|elasticsearch|127.0.0.1|$PES||elastic|wrong||
bq|bigquery|127.0.0.1|$PBQ|proj|||
sf|snowflake|http://127.0.0.1:$PSF|$PSF|SALES.PUBLIC|||
ms|mssql|127.0.0.1|1433|shop|sa|pw||
mg|mongo|127.0.0.1|$MGP|e2edb|||
EOF
python3 "$HERE/scripts/mock_engines.py" $PES $PBQ $PSF & mp=$!
for _ in $(seq 1 50); do curl -s -o /dev/null "http://127.0.0.1:$PES/" && break; sleep 0.1; done

# ---- ClickHouse over HTTP (real server) ----------------------------------------------------------------
use chh
clickhouse-client --port ${ZAP_CH_PORT:-59000} -q "DROP DATABASE IF EXISTS httpe2e" && clickhouse-client --port ${ZAP_CH_PORT:-59000} -q "CREATE DATABASE httpe2e"
o=$(sqlf "SELECT 1 AS ok"); okj "$o"; ck chhttp connect $?
sqlf "CREATE TABLE httpe2e.t (id UInt32, name String, amount Decimal(10,2)) ENGINE = MergeTree ORDER BY id" >/dev/null
sqlf "INSERT INTO httpe2e.t VALUES (1,'ana',10.5),(2,'bob',20),(3,'cy',5)" >/dev/null
sqlf "CREATE VIEW httpe2e.v AS SELECT * FROM httpe2e.t WHERE amount > 6" >/dev/null
o=$(sqlf "SELECT count() AS n FROM httpe2e.t"); [ "$(printf '%s' "$o" | jq -r '.result.result[0].n')" = 3 ]; ck chhttp fixtures $?
ls_ dbs | grep -qx httpe2e; ck chhttp dbs $?
ls_ tables httpe2e | grep -qx t; ck chhttp tables $?
ls_ columns httpe2e.t | grep -q '^amount|'; ck chhttp columns $?
printf 'views' > "$ZAP_STUDIO_TYPEF"; v=$(ls_ tables httpe2e); printf '%s' "$v" | grep -qx v && ! printf '%s' "$v" | grep -qx t; ck chhttp view_filter $?
: > "$ZAP_STUDIO_TYPEF"
o=$(sqlf "SELECT id, name FROM httpe2e.t ORDER BY id"); printf '%s' "$o" > "$T/raw"; [ "$(ls_ grid "$T/raw" | sed -n 1p)" = "id	name" ]; ck chhttp grid $?
o=$(sqlf "SELECT * FROM httpe2e.nope"); printf '%s' "$o" | jq -e '.ok == false' >/dev/null; ck chhttp error_json $?
st=$(ls_ structure httpe2e.t); printf '%s' "$st" | grep -q amount; ck chhttp structure $?
dc=$(ls_ data_compare httpe2e.t httpe2e.t); [ "$(printf '%s' "$dc" | jq -r '[.result.result[].change] | join("")' 2>/dev/null)" = "=" ]; ck chhttp data_compare_same $?
n=$(ls_ dba_list | cut -d'|' -f2 | sed 's/click:dba.//' | head -1); ls_ dba_sql "$n" > "$T/v.sql"; okj "$(ls_ exec "$T/v.sql" | tail -n +2)"; ck chhttp dba_view $?
# cancel: client side + server side KILL QUERY
printf 'SELECT count() FROM numbers(100000000000) WHERE number %% 7 = 999999999 /* zapcancelhttp */\n' > "$T/long.sql"
ZAP_JOB_WAIT=100 ls_ job_start "$T/long.sql" >/dev/null; sleep 1
sc() { clickhouse-client --port ${ZAP_CH_PORT:-59000} -q "SELECT count() FROM system.processes WHERE query LIKE '%zapcancelhttp%' AND query NOT LIKE '%system.processes%'"; }
[ "$(sc)" -ge 1 ]; ck chhttp cancel_server_saw_query $?
ls_ job_cancel >/dev/null; sleep 2
[ "$(sc)" = 0 ] || { clickhouse-client --port ${ZAP_CH_PORT:-59000} -q "KILL QUERY WHERE query LIKE '%zapcancelhttp%' AND query NOT LIKE 'KILL%' SYNC" >/dev/null 2>&1; false; }; ck chhttp cancel_server_stopped $?
clickhouse-client --port ${ZAP_CH_PORT:-59000} -q "DROP DATABASE httpe2e" >/dev/null

# ---- Redis (real server, RESP) ---------------------------------------------------------------------------
use rd
redis-cli -p $RDP FLUSHALL >/dev/null
o=$(sqlf "PING"); [ "$(printf '%s' "$o" | jq -r '.result.result[0].result')" = PONG ]; ck redis connect $?
sqlf "SET zap:name ana" >/dev/null; sqlf "HSET zap:h a 1 b 2" >/dev/null; sqlf "RPUSH zap:l x y z" >/dev/null
o=$(sqlf "GET zap:name"); [ "$(printf '%s' "$o" | jq -r '.result.result[0].result')" = ana ]; ck redis get $?
[ "$(redis-cli -p $RDP GET zap:name)" = ana ]; ck redis wrote_to_real_server $?
o=$(sqlf "HGETALL zap:h"); okj "$o"; ck redis hgetall $?
o=$(sqlf "LRANGE zap:l 0 -1"); okj "$o"; ck redis lrange $?
ls_ dbs | grep -q db0; ck redis dbs $?
ls_ tables db0 2>/dev/null | head -1 | grep -q .; ck redis tables $?
o=$(sqlf "NOSUCHCOMMAND"); printf '%s' "$o" | jq -e '.ok == false' >/dev/null; ck redis error_json $?
redis-cli -p $RDP FLUSHALL >/dev/null

# ---- Elasticsearch / BigQuery / Snowflake: PROTOCOL MOCKS (auth header, request shape, response shape) ----
use es
o=$(sqlf "GET /"); okj "$o"; ck es_mock connect $?
ls_ dbs | head -3 | grep -q .; ck es_mock dbs $?
ls_ tables "$(ls_ dbs | head -1)" 2>/dev/null | grep -q orders || ls_ tables main.main 2>/dev/null | grep -q orders; ck es_mock indices_listed $?
o=$(sqlf "POST /orders/_search {\"query\":{\"match_all\":{}}}"); okj "$o"; ck es_mock search $?
use esbad
o=$(sqlf "GET /"); printf '%s' "$o" | jq -e '.ok == false' >/dev/null; ck es_mock bad_auth_refused $?
use bq
o=$(sqlf "SELECT id, customer, amount FROM sales.orders"); okj "$o" && [ "$(printf '%s' "$o" | jq -r '.result.result | length')" = 2 ]; ck bq_mock query $?
ls_ dbs | grep -qx proj && ls_ schemas proj | grep -qx sales; ck bq_mock project_and_datasets $?
ls_ tables sales 2>/dev/null | grep -qx orders || ls_ tables proj.sales 2>/dev/null | grep -qx orders; ck bq_mock tables $?
o=$(sqlf "SELECT SLOW"); okj "$o"; ck bq_mock async_job_polled $?
o=$(sqlf "SELECT BADSQL"); printf '%s' "$o" | jq -e '.ok == false' >/dev/null; ck bq_mock error_json $?
printf 'BIGQUERY_ACCESS_TOKEN=wrong\n' > "$ZAP_STUDIO_OAUTH"; o=$(sqlf "SELECT 1"); printf '%s' "$o" | jq -e '.ok == false' >/dev/null; ck bq_mock bad_token_refused $?
printf 'BIGQUERY_ACCESS_TOKEN=bqtok\nSNOWFLAKE_TOKEN=sftok\n' > "$ZAP_STUDIO_OAUTH"
use sf
o=$(sqlf "SELECT id, customer, amount FROM orders"); okj "$o" && [ "$(printf '%s' "$o" | jq -r '.result.result | length')" = 2 ]; ck sf_mock query $?
ls_ dbs | grep -qx SALES; ck sf_mock databases $?
o=$(sqlf "SELECT SLOW"); okj "$o"; ck sf_mock async_statement_polled $?
o=$(sqlf "BAD SQL"); printf '%s' "$o" | jq -e '.ok == false' >/dev/null; ck sf_mock error_json $?

# ---- MongoDB over OP_MSG (real mongod, no auth) ----------------------------------------------------------
if python3 -c "import socket,sys; s=socket.socket(); s.settimeout(0.5); sys.exit(0 if s.connect_ex(('127.0.0.1',$MGP))==0 else 1)"; then
  use mg
  ZE_HOST=127.0.0.1 ZE_PORT=$MGP python3 - "$HERE/studio" <<'PY'
import sys; sys.path.insert(0, sys.argv[1])
import engines
m = engines.Mongo(); m.connect()
m.run("e2edb", {"dropDatabase": 1})
m.run("e2edb", {"insert": "people", "documents": [{"name": "ana", "age": 30, "tags": ["a", "b"]}, {"name": "bob", "age": 41}, {"name": "cy", "age": 22, "addr": {"city": "x"}}]})
PY
  o=$(sqlf "ping"); okj "$o"; ck mongo ping $?
  o=$(sqlf "find people {} limit 10"); [ "$(printf '%s' "$o" | jq -r '.result.result | length')" = 3 ]; ck mongo find $?
  o=$(sqlf 'find people {"age": {"$gt": 25}}'); [ "$(printf '%s' "$o" | jq -r '.result.result | length')" = 2 ]; ck mongo find_filter $?
  o=$(sqlf "count people"); [ "$(printf '%s' "$o" | jq -r '.result.result[0].count')" = 3 ]; ck mongo count $?
  ls_ dbs | grep -qx e2edb; ck mongo dbs $?
  ls_ tables e2edb.collections | grep -qx people; ck mongo collections $?
  ls_ columns e2edb.collections.people | grep -q '^age|'; ck mongo columns_infer $?
  o=$(sqlf "SELECT * FROM people"); printf '%s' "$o" | jq -e '.ok == false' >/dev/null; ck mongo sql_refused_json $?
  o=$(sqlf "find people {bad json"); printf '%s' "$o" | jq -e '.ok == false' >/dev/null; ck mongo bad_filter_json $?
  ZE_HOST=127.0.0.1 ZE_PORT=$MGP python3 -c "
import sys; sys.path.insert(0,'$HERE/studio'); import engines
m=engines.Mongo(); m.connect(); m.run('e2edb',{'dropDatabase':1})"
else
  echo "E2E mongo SKIPPED (no mongod on $MGP; run scripts/zap_engines.sh up)"
fi

# ---- SQL Server: FAKE sqlcmd (checks the arguments Studio builds and the output parsing, not a server) ----
cat > "$T/bin/sqlcmd" <<'EOF'
#!/bin/sh
echo "$*" > "${ZAP_FAKE_SQLCMD_ARGS:-/dev/null}"
printf 'id|name\n1|ana\n2|bob\n'
EOF
chmod +x "$T/bin/sqlcmd"; export ZAP_FAKE_SQLCMD_ARGS="$T/sqlcmd.args"
use ms
o=$(sqlf "SELECT id, name FROM shop.dbo.users"); okj "$o" && grep -q -- '-S' "$T/sqlcmd.args"; ck mssql_fake argument_shape $?

echo "E2E total pass=$PASS fail=$FAILS"
[ "$FAILS" = 0 ]
