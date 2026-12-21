#!/bin/bash
# Real engines in user space for end-to-end tests of Zap Studio (no root, no docker).
#   scripts/zap_engines.sh install     fetch postgres/mysql/redis (micromamba conda-forge), duckdb CLI, clickhouse binary
#   scripts/zap_engines.sh install_trino|install_bq   Trino 484 (+ JDK 25) and the goccy BigQuery emulator
#   scripts/zap_engines.sh install_mssql|install_es|install_odbc   SQL Server 2022 (+ go-sqlcmd), Elasticsearch 9.2, ODBC mssql-tools18 sqlcmd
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

# dl URL FILE: download to FILE.part and rename only when complete (an interrupted run never leaves a half file that looks done)
dl() { [ -s "$2" ] || { curl -fsSL -o "$2.part" "$1" && mv "$2.part" "$2"; }; }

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
  [ -x jdk/bin/java ] || { dl "https://api.adoptium.net/v3/binary/latest/25/ga/linux/x64/jdk/hotspot/normal/eclipse" jdk.tgz && mkdir -p jdk && tar xzf jdk.tgz -C jdk --strip-components=1; }
  [ -d trino-server-core-$V ] || { dl "https://github.com/trinodb/trino/releases/download/$V/trino-server-core-$V.tar.gz" core.tgz && tar xzf core.tgz; }
  S="$PWD/trino-server-core-$V"; mkdir -p "$S/plugin" "$S/etc/catalog" "$PWD/data"
  for pl in tpch memory; do [ -d "$S/plugin/$pl" ] || { dl "https://github.com/trinodb/trino/releases/download/$V/trino-$pl-$V.zip" $pl.zip && unzip -qo $pl.zip -d "$S/plugin"; }; done
  printf 'node.environment=zap\nnode.id=zap-e2e\nnode.data-dir=%s/data\n' "$PWD" > "$S/etc/node.properties"
  printf -- '-server\n-Xmx1G\n-XX:+ExitOnOutOfMemoryError\n-XX:+UseG1GC\n--enable-native-access=ALL-UNNAMED\n--add-opens=java.base/java.nio=ALL-UNNAMED\n-Djdk.attach.allowAttachSelf=true\n--add-modules=jdk.incubator.vector\n' > "$S/etc/jvm.config"
  printf 'coordinator=true\nnode-scheduler.include-coordinator=true\nhttp-server.http.port=%s\ndiscovery.uri=http://127.0.0.1:%s\n' "$TRP" "$TRP" > "$S/etc/config.properties"
  printf 'connector.name=tpch\n' > "$S/etc/catalog/tpch.properties"; printf 'connector.name=memory\n' > "$S/etc/catalog/memory.properties"
  # the bundled launcher needs `arch`: start java directly
  printf '#!/bin/bash\ncd %s\nexec %s/jdk/bin/java $(grep -v "^#" etc/jvm.config | tr "\\n" " ") -Dnode.environment=zap -Dnode.id=zap-e2e -Dnode.data-dir=%s/data -Dconfig=etc/config.properties -cp "%s/lib/*" io.trino.server.TrinoServer\n' "$S" "$PWD" "$PWD" "$S" > run.sh; chmod +x run.sh
}
install_bq() {
  mkdir -p "$E/bq" && cd "$E/bq" || exit 1
  [ -x bigquery-emulator ] || { dl https://github.com/goccy/bigquery-emulator/releases/download/v0.8.1/bigquery-emulator_v0.8.1_linux_amd64.tar.gz bq.tgz && tar xzf bq.tgz; }
}
install_odbc() {
  # ODBC mssql-tools18 sqlcmd (+ msodbcsql18, unixODBC) extracted without root; the second supported sqlcmd flavor.
  # Use it with: ZAP_SQLCMD_DIR=$ZAP_ENGINES/odbc/bin scripts/zap_engines_e2e.sh ms   (or ZE_SQLCMD=$ZAP_ENGINES/odbc/bin/sqlcmd)
  mkdir -p "$E/odbc/dl" "$E/odbc/root" "$E/odbc/bin" "$E/odbc/etc" && cd "$E/odbc" || exit 1
  M=https://packages.microsoft.com/ubuntu/22.04/prod/pool/main/m; U=http://archive.ubuntu.com/ubuntu/pool/main/u/unixodbc
  last() { curl -sL "$1/" | grep -o "$2"'_[^"<> ]*amd64\.deb' | sort -uV | tail -1; }
  T=$(last $M/mssql-tools18 mssql-tools18); O=$(last $M/msodbcsql18 msodbcsql18)
  dl "$M/mssql-tools18/$T" "dl/$T"
  dl "$M/msodbcsql18/$O" "dl/$O"
  for n in libodbc2 libodbcinst2; do
    f="${n}_2.3.12-1ubuntu0.24.04.1_amd64.deb"   # fixed name: the archive answers 403 to directory listings
    [ -s "dl/$f" ] || curl -sfL -o "dl/$f" "$U/$f" || curl -sfL -o "dl/$f" "http://security.ubuntu.com/ubuntu/pool/main/u/unixodbc/$f" || echo "could not fetch $f" >&2
  done
  debx() { local t; t=$(mktemp -d); ( cd "$t" && ar x "$1" && tar -xf data.tar.* -C "$2" ); rm -rf "$t"; }
  for d in dl/*.deb; do debx "$PWD/$d" "$PWD/root"; done
  drv=$(ls "$E"/odbc/root/opt/microsoft/msodbcsql18/lib64/libmsodbcsql-*.so.* | head -1)
  printf '[ODBC Driver 18 for SQL Server]\nDescription=Microsoft ODBC Driver 18 for SQL Server\nDriver=%s\nUsageCount=1\n' "$drv" > etc/odbcinst.ini; : > etc/odbc.ini
  printf '#!/bin/sh\nexport ODBCSYSINI=%s/odbc/etc LD_LIBRARY_PATH=%s/odbc/root/usr/lib/x86_64-linux-gnu\nexec %s/odbc/root/opt/mssql-tools18/bin/sqlcmd "$@"\n' "$E" "$E" "$E" > bin/sqlcmd; chmod +x bin/sqlcmd
  bin/sqlcmd '-?' | head -2
}

install_mssql() {
  # SQL Server 2022 (Developer) without root: deb extracted, three missing libs stubbed (OpenLDAP lber/ldap, sssd idmap: unused for SQL logins),
  # started through `unshare -Urm` so /var/opt/mssql is our data dir. Unsupported by Microsoft; telemetry is off (the server died on its timer).
  mkdir -p "$E/mssql/data" "$E/mssql/stub" "$E/mssql/cli" && cd "$E/mssql" || exit 1
  P=https://packages.microsoft.com/ubuntu/22.04/mssql-server-2022/pool/main/m/mssql-server
  DEB=$(curl -sL "$P/" | grep -o 'mssql-server_[^"<> ]*amd64\.deb' | sort -uV | tail -1)
  dl "$P/$DEB" server.deb || exit 1
  mkdir -p x && [ -x x/opt/mssql/bin/sqlservr ] || { t=$(mktemp -d); ( cd "$t" && ar x "$E/mssql/server.deb" && tar -xf data.tar.* -C "$E/mssql/x" ); rm -rf "$t"; }
  for n in ber:liblber-2.5.so.0 ldap:libldap-2.5.so.0 sss:libsss_nss_idmap.so.0; do
    gcc -shared -fPIC -Wl,--version-script="$ROOT/scripts/mssql_stub/${n%%:*}.map" -Wl,-soname,"${n#*:}" "$ROOT/scripts/mssql_stub/${n%%:*}.c" -o "stub/${n#*:}" || exit 1
  done
  [ -x cli/sqlcmd ] || { curl -sL "https://github.com/microsoft/go-sqlcmd/releases/latest/download/sqlcmd-linux-amd64.tar.bz2" | tar -xj -C cli; }
  printf '[telemetry]\ncustomerfeedback = false\nuserrequestedlocalauditdirectory = \n\n[memory]\nmemorylimitmb = 3072\n' > data/mssql.conf
  cat > run.sh <<'RUN'
#!/bin/sh
# runs sqlservr in a private mount namespace where /var/opt/mssql is our data dir (no root needed)
D="$(cd "$(dirname "$0")" && pwd)"
export LD_LIBRARY_PATH="$D/stub" ACCEPT_EULA=Y MSSQL_PID=Developer MSSQL_TELEMETRY_ENABLED=FALSE MSSQL_SA_PASSWORD="${ZAP_MSSQL_PASS:-Zap_Str0ng!pw}" MSSQL_TCP_PORT="${ZAP_MSSQL_PORT:-51433}"
exec unshare -Urm sh -c "mount -t tmpfs tmpfs /var/opt && mkdir -p /var/opt/mssql && mount --bind '$D/data' /var/opt/mssql && exec '$D/x/opt/mssql/bin/sqlservr'"
RUN
  chmod +x run.sh
}

install_es() {
  # Elasticsearch 9.2 (HTTPS 59210, user elastic / zapelastic1) with the test CA copied into config/certs (run `up` once first to create them)
  V=9.2.0; mkdir -p "$E/es" && cd "$E/es" || exit 1
  [ -d elasticsearch-$V ] || { dl "https://artifacts.elastic.co/downloads/elasticsearch/elasticsearch-$V-linux-x86_64.tar.gz" es.tar.gz && tar xzf es.tar.gz; }
  S="$PWD/elasticsearch-$V"; mkdir -p "$S/config/certs" "$D/es" "$L/es"
  [ -f "$CERTS/srv.crt" ] && cp "$CERTS/srv.crt" "$CERTS/srv.key" "$CERTS/ca.pem" "$S/config/certs/" 2>/dev/null
  printf 'cluster.name: zap-e2e\ndiscovery.type: single-node\nnetwork.host: 127.0.0.1\nhttp.port: 59210\ntransport.port: 59300\nxpack.security.enabled: true\nxpack.security.transport.ssl.enabled: false\nxpack.security.http.ssl.enabled: true\nxpack.security.http.ssl.key: certs/srv.key\nxpack.security.http.ssl.certificate: certs/srv.crt\nxpack.security.http.ssl.certificate_authorities: [ "certs/ca.pem" ]\nxpack.ml.enabled: false\nxpack.watcher.enabled: false\npath.data: %s/es\npath.logs: %s/es\n' "$D" "$L" > "$S/config/elasticsearch.yml"
  ( cd "$S" && rm -f config/elasticsearch.keystore && bin/elasticsearch-keystore create >/dev/null 2>&1; echo -n zapelastic1 | bin/elasticsearch-keystore add -x -f bootstrap.password >/dev/null 2>&1 )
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
case "${1:-status}" in install) install ;; install_trino) install_trino ;; install_bq) install_bq ;; install_odbc) install_odbc ;; install_mssql) install_mssql ;; install_es) install_es ;; up) up ;; down) down ;; status) status ;; env) envp ;; *) echo "usage: $0 install|install_trino|install_bq|install_odbc|install_mssql|install_es|up|down|status|env" ;; esac
