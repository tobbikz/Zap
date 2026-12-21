#!/bin/bash
# Real engines in user space for end-to-end tests of Zap Studio (no root, no docker).
#   scripts/zap_engines.sh install     fetch postgres/mysql/redis (micromamba conda-forge), duckdb CLI, clickhouse binary
#   scripts/zap_engines.sh install_trino|install_bq   Trino 484 (+ JDK 25) and the goccy BigQuery emulator
#   scripts/zap_engines.sh up|down|status
#   scripts/zap_engines.sh env         print PATH/ports to `eval`
# Optional heavy engines are started by `up` when they are installed under $ZAP_ENGINES:
#   es/elasticsearch-9.2.0 (59210 HTTPS, elastic/zapelastic1, certs copied into config/certs; tarball from artifacts.elastic.co)
#   mssql (SQL Server 2022 deb extracted into mssql/x, stub libs in mssql/stub, go-sqlcmd in mssql/cli, run.sh; 51433, sa / Zap_Str0ng!pw)
#   trino (install_trino; 58080)    bq (install_bq; 59050, project zapproj, dataset ds1)
# SQL Server note: this unprivileged setup (unshare + stub libraries) is unsupported by Microsoft; mssql/data/mssql.conf disables
# telemetry because sqlservr crashed on a background timer otherwise.
# Layout: $ZAP_ENGINES (default ~/.local/zap-engines); data dirs under $ZAP_ENGINES/data
set -u
E="${ZAP_ENGINES:-$HOME/.local/zap-engines}"
D="$E/data"; L="$E/logs"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
PGP=55432; MYP=53306; CHP=59000; CHH=58123; RDP=56379; MGP=57018; MGS=57020; CHS=59440; CHSH=58443; TRP=58080; BQP=59050; CERTS="$E/certs"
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

install_trino() {
  mkdir -p "$E/trino" && cd "$E/trino" || exit 1
  V=484
  [ -x jdk/bin/java ] || { curl -sL -o jdk.tgz "https://api.adoptium.net/v3/binary/latest/25/ga/linux/x64/jdk/hotspot/normal/eclipse" && mkdir -p jdk && tar xzf jdk.tgz -C jdk --strip-components=1; }
  [ -d trino-server-core-$V ] || { curl -sL -o core.tgz "https://github.com/trinodb/trino/releases/download/$V/trino-server-core-$V.tar.gz" && tar xzf core.tgz; }
  S="$PWD/trino-server-core-$V"; mkdir -p "$S/plugin" "$S/etc/catalog" "$PWD/data"
  for pl in tpch memory; do [ -d "$S/plugin/$pl" ] || { curl -sL -o $pl.zip "https://github.com/trinodb/trino/releases/download/$V/trino-$pl-$V.zip" && unzip -qo $pl.zip -d "$S/plugin"; }; done
  printf 'node.environment=zap\nnode.id=zap-e2e\nnode.data-dir=%s/data\n' "$PWD" > "$S/etc/node.properties"
  printf -- '-server\n-Xmx1G\n-XX:+ExitOnOutOfMemoryError\n-XX:+UseG1GC\n--enable-native-access=ALL-UNNAMED\n--add-opens=java.base/java.nio=ALL-UNNAMED\n-Djdk.attach.allowAttachSelf=true\n--add-modules=jdk.incubator.vector\n' > "$S/etc/jvm.config"
  printf 'coordinator=true\nnode-scheduler.include-coordinator=true\nhttp-server.http.port=%s\ndiscovery.uri=http://127.0.0.1:%s\n' "$TRP" "$TRP" > "$S/etc/config.properties"
  printf 'connector.name=tpch\n' > "$S/etc/catalog/tpch.properties"; printf 'connector.name=memory\n' > "$S/etc/catalog/memory.properties"
  # the bundled launcher needs `arch`: start java directly
  printf '#!/bin/bash\ncd %s\nexec %s/jdk/bin/java $(grep -v "^#" etc/jvm.config | tr "\\n" " ") -Dnode.environment=zap -Dnode.id=zap-e2e -Dnode.data-dir=%s/data -Dconfig=etc/config.properties -cp "%s/lib/*" io.trino.server.TrinoServer\n' "$S" "$PWD" "$PWD" "$S" > run.sh; chmod +x run.sh
}
install_bq() {
  mkdir -p "$E/bq" && cd "$E/bq" || exit 1
  [ -x bigquery-emulator ] || { curl -sL -o bq.tgz https://github.com/goccy/bigquery-emulator/releases/download/v0.8.1/bigquery-emulator_v0.8.1_linux_amd64.tar.gz && tar xzf bq.tgz; }
}
up_extra() {
  [ -x "$E/es/elasticsearch-9.2.0/bin/elasticsearch" ] && ! curl -sk -o /dev/null "https://127.0.0.1:59210/" && ( cd "$E/es/elasticsearch-9.2.0" && ES_JAVA_OPTS="-Xms512m -Xmx512m" bin/elasticsearch -d -p "$D/es.pid" >/dev/null 2>&1 )
  [ -x "$E/mssql/run.sh" ] && ! pgrep -f 'mssql/bin/sqlservr' >/dev/null && ( cd "$E/mssql" && setsid nohup ./run.sh >sql.out 2>&1 & )
  [ -x "$E/trino/run.sh" ] && ! curl -s "http://127.0.0.1:$TRP/v1/info" >/dev/null 2>&1 && ( cd "$E/trino" && setsid nohup ./run.sh >trino.out 2>&1 & )
  [ -x "$E/bq/bigquery-emulator" ] && ! curl -s "http://127.0.0.1:$BQP/bigquery/v2/projects/zapproj/datasets" >/dev/null 2>&1 && ( cd "$E/bq" && setsid nohup ./bigquery-emulator --project=zapproj --dataset=ds1 --port=$BQP >bq.out 2>&1 & )
  return 0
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
  # test CA + server certificate (CN=localhost, SAN 127.0.0.1) for the TLS checks of ClickHouse and MongoDB
  if [ ! -f "$CERTS/srv.pem" ]; then
    mkdir -p "$CERTS"; ( cd "$CERTS" &&
      openssl req -x509 -newkey rsa:2048 -nodes -keyout ca.key -out ca.pem -days 3650 -subj "/CN=zap-test-ca" -addext "basicConstraints=critical,CA:TRUE" -addext "keyUsage=critical,keyCertSign,cRLSign" >/dev/null 2>&1 &&
      openssl req -newkey rsa:2048 -nodes -keyout srv.key -out srv.csr -subj "/CN=localhost" >/dev/null 2>&1 &&
      printf "subjectAltName=DNS:localhost,IP:127.0.0.1" > san.ext &&
      openssl x509 -req -in srv.csr -CA ca.pem -CAkey ca.key -CAcreateserial -out srv.crt -days 3650 -extfile san.ext >/dev/null 2>&1 &&
      cat srv.key srv.crt > srv.pem )
  fi
  mkdir -p "$D/ch"
  if ! curl -s "http://127.0.0.1:$CHH/ping" >/dev/null 2>&1; then
    ( cd "$D/ch" && setsid nohup "$CH" server -- --path="$D/ch/" --tcp_port=$CHP --http_port=$CHH --listen_host=127.0.0.1 \
        --tcp_port_secure=$CHS --https_port=$CHSH --openSSL.server.certificateFile="$CERTS/srv.crt" --openSSL.server.privateKeyFile="$CERTS/srv.key" \
        --openSSL.server.caConfig="$CERTS/ca.pem" --openSSL.server.verificationMode=none --openSSL.server.loadDefaultCAFile=true \
        --logger.log="$L/ch.log" --logger.errorlog="$L/ch.err" >"$L/ch.out" 2>&1 & )
  fi
  "$BIN/redis-cli" -p $RDP ping >/dev/null 2>&1 || setsid nohup "$BIN/redis-server" --port $RDP --bind 127.0.0.1 --dir "$D" --daemonize no >"$L/redis.log" 2>&1 &
  if [ -x "$MONGOD" ]; then
    mkdir -p "$D/mongo2"
    "$BIN/python3" -c "import socket,sys; s=socket.socket(); s.settimeout(0.3); sys.exit(0 if s.connect_ex(('127.0.0.1',$MGP))==0 else 1)" 2>/dev/null || python3 -c "import socket,sys; s=socket.socket(); s.settimeout(0.3); sys.exit(0 if s.connect_ex(('127.0.0.1',$MGP))==0 else 1)" ||
      setsid nohup "$MONGOD" --dbpath "$D/mongo2" --port $MGP --bind_ip 127.0.0.1 >"$L/mongo2.log" 2>&1 &
  fi
  if [ -x "$MONGOD" ] && [ -f "$CERTS/srv.pem" ]; then
    # auth + TLS instance: user zapadmin / s3cret (root), database e2edb with two documents
    if ! python3 -c "import socket,sys; s=socket.socket(); s.settimeout(0.3); sys.exit(0 if s.connect_ex(('127.0.0.1',$MGS))==0 else 1)"; then
      if [ ! -d "$D/mongo3" ]; then
        mkdir -p "$D/mongo3"
        "$MONGOD" --dbpath "$D/mongo3" --port $MGS --bind_ip 127.0.0.1 --fork --logpath "$L/mongo3a.log" >/dev/null 2>&1
        for _ in $(seq 1 30); do python3 -c "import socket,sys; s=socket.socket(); s.settimeout(0.3); sys.exit(0 if s.connect_ex(('127.0.0.1',$MGS))==0 else 1)" && break; sleep 0.5; done
        ZE_HOST=127.0.0.1 ZE_PORT=$MGS python3 -c "
import sys; sys.path.insert(0, '$ROOT/studio'); import engines
m = engines.Mongo(); m.connect()
m.run('admin', {'createUser': 'zapadmin', 'pwd': 's3cret', 'roles': [{'role': 'root', 'db': 'admin'}]})
m.run('e2edb', {'insert': 'people', 'documents': [{'name': 'ana', 'age': 30}, {'name': 'bob', 'age': 41}]})"
        "$MONGOD" --dbpath "$D/mongo3" --shutdown >/dev/null 2>&1; sleep 2
      fi
      setsid nohup "$MONGOD" --dbpath "$D/mongo3" --port $MGS --bind_ip 127.0.0.1 --auth --tlsMode requireTLS --tlsCertificateKeyFile "$CERTS/srv.pem" \
        --tlsCAFile "$CERTS/ca.pem" --tlsAllowConnectionsWithoutCertificates >"$L/mongo3.log" 2>&1 &
    fi
  fi
  up_extra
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
  pkill -f "mongod --dbpath $D/mongo3" 2>/dev/null
  "$BIN/redis-cli" -p $RDP shutdown nosave >/dev/null 2>&1
  [ -f "$D/es.pid" ] && kill "$(cat "$D/es.pid")" 2>/dev/null
  pkill -f "$E/mssql/x/opt/mssql/bin/sqlservr" 2>/dev/null
  pkill -f "$E/trino/trino-server-core" 2>/dev/null
  pkill -f "$E/bq/bigquery-emulator" 2>/dev/null
  echo down
}
envp() {
  echo "export PATH=$BIN:$E/duck:$E/ch:\$PATH"
  echo "export ZAP_PG_PORT=$PGP ZAP_MY_PORT=$MYP ZAP_CH_PORT=$CHP ZAP_CH_HTTP=$CHH ZAP_REDIS_PORT=$RDP ZAP_MONGO_PORT=$MGP ZAP_MONGO_SECURE_PORT=$MGS ZAP_CH_SECURE_PORT=$CHS ZAP_CERTS=$CERTS ZAP_PG_SOCK=$D ZAP_TRINO_PORT=$TRP ZAP_BQ_EMU_PORT=$BQP"
}
case "${1:-status}" in install) install ;; install_trino) install_trino ;; install_bq) install_bq ;; up) up ;; down) down ;; status) status ;; env) envp ;; *) echo "usage: $0 install|install_trino|install_bq|up|down|status|env" ;; esac
