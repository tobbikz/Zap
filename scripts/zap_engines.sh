#!/bin/bash
# Real engines in user space for end-to-end tests of Zap Studio (no root, no docker).
#   scripts/zap_engines.sh install     fetch postgres/mysql/redis (micromamba conda-forge), duckdb CLI, clickhouse binary
#   scripts/zap_engines.sh up|down|status
#   scripts/zap_engines.sh env         print PATH/ports to `eval`
# Layout: $ZAP_ENGINES (default ~/.local/zap-engines); data dirs under $ZAP_ENGINES/data
set -u
E="${ZAP_ENGINES:-$HOME/.local/zap-engines}"
D="$E/data"; L="$E/logs"
PGP=55432; MYP=53306; CHP=59000; CHH=58123; RDP=56379; MGP=57018
MONGOD="$E/env2/bin/mongod"   # conda-forge `mongodb` (micromamba create -p env2 mongodb)
BIN="$E/env/bin"; CH="$E/ch/clickhouse"; DUCK="$E/duck/duckdb"
export PATH="$BIN:$E/duck:$PATH"

install() {
  mkdir -p "$E" && cd "$E" || exit 1
  [ -x bin/micromamba ] || curl -Ls https://micro.mamba.pm/api/micromamba/linux-64/latest | tar -xj bin/micromamba
  MAMBA_ROOT_PREFIX="$E/mamba" ./bin/micromamba create -y -p "$E/env" -c conda-forge postgresql mysql-server mysql-client redis-server
  mkdir -p duck && [ -x duck/duckdb ] || curl -sL https://github.com/duckdb/duckdb/releases/latest/download/duckdb-cli-linux-amd64.tar.gz | tar -xz -C duck
  mkdir -p ch && [ -x ch/clickhouse ] || { curl -sS -o ch/clickhouse https://builds.clickhouse.com/master/amd64/clickhouse && chmod +x ch/clickhouse && ch/clickhouse --version; }
}

up() {
  mkdir -p "$D" "$L"
  if [ ! -d "$D/pg" ]; then
    "$BIN/initdb" -D "$D/pg" -A trust -U zap >"$L/pg-init.log" 2>&1 || { echo "initdb failed"; return 1; }
    openssl req -new -x509 -days 30 -nodes -text -subj /CN=localhost -out "$D/pg/server.crt" -keyout "$D/pg/server.key" >/dev/null 2>&1
    chmod 600 "$D/pg/server.key"
    printf "ssl = on\nport = %s\nlisten_addresses = '127.0.0.1'\nunix_socket_directories = '%s'\n" "$PGP" "$D" >>"$D/pg/postgresql.conf"
  fi
  grep -q pg_stat_statements "$D/pg/postgresql.conf" || echo "shared_preload_libraries = 'pg_stat_statements'" >>"$D/pg/postgresql.conf"
  "$BIN/pg_ctl" -D "$D/pg" -l "$L/pg.log" -w start >/dev/null 2>&1 || true
  if [ ! -d "$D/my" ]; then
    "$BIN/mysqld" --initialize-insecure --datadir="$D/my" --basedir="$E/env" >"$L/my-init.log" 2>&1 || { echo "mysql init failed"; return 1; }
  fi
  if ! "$BIN/mysqladmin" -h 127.0.0.1 -P $MYP -u root ping >/dev/null 2>&1; then
    setsid nohup "$BIN/mysqld" --datadir="$D/my" --basedir="$E/env" --port=$MYP --bind-address=127.0.0.1 --socket="$D/my.sock" \
      --mysqlx=OFF --pid-file="$D/my.pid" >"$L/my.log" 2>&1 &
  fi
  mkdir -p "$D/ch"
  if ! curl -s "http://127.0.0.1:$CHH/ping" >/dev/null 2>&1; then
    ( cd "$D/ch" && setsid nohup "$CH" server -- --path="$D/ch/" --tcp_port=$CHP --http_port=$CHH --listen_host=127.0.0.1 \
        --logger.log="$L/ch.log" --logger.errorlog="$L/ch.err" >"$L/ch.out" 2>&1 & )
  fi
  "$BIN/redis-cli" -p $RDP ping >/dev/null 2>&1 || setsid nohup "$BIN/redis-server" --port $RDP --bind 127.0.0.1 --dir "$D" --daemonize no >"$L/redis.log" 2>&1 &
  if [ -x "$MONGOD" ]; then
    mkdir -p "$D/mongo2"
    "$BIN/python3" -c "import socket,sys; s=socket.socket(); s.settimeout(0.3); sys.exit(0 if s.connect_ex(('127.0.0.1',$MGP))==0 else 1)" 2>/dev/null || python3 -c "import socket,sys; s=socket.socket(); s.settimeout(0.3); sys.exit(0 if s.connect_ex(('127.0.0.1',$MGP))==0 else 1)" ||
      setsid nohup "$MONGOD" --dbpath "$D/mongo2" --port $MGP --bind_ip 127.0.0.1 >"$L/mongo2.log" 2>&1 &
  fi
  for _ in $(seq 1 60); do status_quiet && break; sleep 1; done
  status
}

status_quiet() {
  "$BIN/psql" -h 127.0.0.1 -p $PGP -U zap -d postgres -Atc 'select 1' >/dev/null 2>&1 &&
  "$BIN/mysqladmin" -h 127.0.0.1 -P $MYP -u root ping >/dev/null 2>&1 &&
  curl -s "http://127.0.0.1:$CHH/ping" >/dev/null 2>&1 &&
  "$BIN/redis-cli" -p $RDP ping >/dev/null 2>&1
}
status() {
  "$BIN/psql" -h 127.0.0.1 -p $PGP -U zap -d postgres -Atc 'select version()' 2>&1 | cut -c1-60 | sed 's/^/postgres  /'
  "$BIN/mysql" -h 127.0.0.1 -P $MYP -u root -Nse 'select version()' 2>&1 | sed 's/^/mysql     /'
  curl -s "http://127.0.0.1:$CHH/?query=select%20version()" 2>&1 | sed 's/^/clickhouse /'
  "$BIN/redis-cli" -p $RDP ping 2>&1 | sed 's/^/redis     /'
  "$DUCK" -no-agent -csv -c 'select version()' 2>&1 | tail -1 | sed 's/^/duckdb    /'
  python3 -c "import socket; s=socket.socket(); s.settimeout(0.5); print('mongo      up' if s.connect_ex(('127.0.0.1',$MGP))==0 else 'mongo      not running (optional: needs $MONGOD)')"
}
down() {
  "$BIN/pg_ctl" -D "$D/pg" -m fast stop >/dev/null 2>&1
  "$BIN/mysqladmin" -h 127.0.0.1 -P $MYP -u root shutdown >/dev/null 2>&1
  pkill -f "clickhouse server" 2>/dev/null
  pkill -f "mongod --dbpath $D/mongo2" 2>/dev/null
  "$BIN/redis-cli" -p $RDP shutdown nosave >/dev/null 2>&1
  echo down
}
envp() {
  echo "export PATH=$BIN:$E/duck:$E/ch:\$PATH"
  echo "export ZAP_PG_PORT=$PGP ZAP_MY_PORT=$MYP ZAP_CH_PORT=$CHP ZAP_CH_HTTP=$CHH ZAP_REDIS_PORT=$RDP ZAP_MONGO_PORT=$MGP ZAP_PG_SOCK=$D"
}
case "${1:-status}" in install) install ;; up) up ;; down) down ;; status) status ;; env) envp ;; *) echo "usage: $0 install|up|down|status|env" ;; esac
