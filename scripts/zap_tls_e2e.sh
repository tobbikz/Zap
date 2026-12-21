#!/bin/bash
# TLS options of a connection (`ca=` trust anchor, `cert=` + `key=` client certificate) against REAL servers started with their own
# temporary data directories and certificate checks switched on: postgres (hostssl + clientcert=verify-full), mysql (REQUIRE X509),
# ClickHouse (native TLS + HTTPS with verificationMode=strict), MongoDB (client certificate required), SQL Server (CA-signed
# certificate, only `ca=` applies to SQL logins). Needs `scripts/zap_engines.sh up` once (binaries + test CA in $ZAP_ENGINES/certs).
# Usage: scripts/zap_tls_e2e.sh [pg my ch mongo ms]        prints `TLS engine check=ok|FAIL`
set -u
HERE="$(cd "$(dirname "$0")/.." && pwd)"
E="${ZAP_ENGINES:-$HOME/.local/zap-engines}"
export PATH="${ZAP_SQLCMD_DIR:+$ZAP_SQLCMD_DIR:}$E/env/bin:$E/ch:$E/mssql/cli:$PATH" CURSOR_AGENT=
CERTS="${ZAP_CERTS:-$E/certs}"
T="$(mktemp -d /tmp/zap_tls.XXXXXX)"
PIDS=""
cleanup() { for p in $PIDS; do kill "$p" 2>/dev/null; done; sleep 1; for p in $PIDS; do kill -9 "$p" 2>/dev/null; done; [ -n "${TLS_KEEP:-}" ] || rm -rf "$T"; }
trap cleanup EXIT
want="${*:-pg my ch mongo}"
FAILS=0; PASS=0
ck() { if [ "$3" = 0 ]; then echo "TLS $1 $2=ok"; PASS=$((PASS+1)); else echo "TLS $1 $2=FAIL"; FAILS=$((FAILS+1)); fi; }
[ -f "$CERTS/ca.pem" ] || { echo "no test CA in $CERTS (run scripts/zap_engines.sh up)"; exit 2; }

export ZAP_STUDIO_CONNS="$T/conns" ZAP_STUDIO_ACTIVE="$T/active" ZAP_STUDIO_CACHE="$T/cache" ZAP_STUDIO_CACHE_TTL=0 ZAP_STUDIO_TYPEF="$T/typef" \
  ZAP_STUDIO_BRIDGE="$T/br.sock" ZAP_STUDIO_AUDIT="$T/audit" ZAP_STUDIO_TX="$T/tx" ZAP_STUDIO_HIST="$T/hist" ZAP_STUDIO_JOB="$T/job" ZAP_STUDIO_SYSF="$T/sysf" ZAP_STUDIO_PINS="$T/pins"
LS="$HERE/studio/db.lyn"
sqlf() { printf '%s\n' "$1" > "$T/q.sql"; "${LYN_BIN:-lyn}" --eval "$LS" exec "$T/q.sql" | tail -n +2; }
use() { echo "$1" > "$ZAP_STUDIO_ACTIVE"; }
val() { printf '%s' "$1" | jq -r "$2" 2>/dev/null; }
okj() { printf '%s' "$1" | jq -e '.ok == true' >/dev/null 2>&1; }
badj() { printf '%s' "$1" | jq -e '.ok == false' >/dev/null 2>&1; }
waitport() { for _ in $(seq 1 120); do python3 -c "import socket,sys; s=socket.socket(); s.settimeout(0.3); sys.exit(0 if s.connect_ex(('127.0.0.1',$1))==0 else 1)" && return 0; sleep 0.5; done; return 1; }

# ---- certificates: server (CN=localhost, SAN 127.0.0.1 / localhost) and client are signed by the test CA; a rogue CA signs a second client
cd "$T" || exit 1
mk_client() { # name ca.pem ca.key
  openssl req -newkey rsa:2048 -nodes -keyout "$1.key" -out "$1.csr" -subj "/CN=$4" >/dev/null 2>&1
  printf 'extendedKeyUsage=clientAuth\nkeyUsage=digitalSignature' > "$1.ext"
  openssl x509 -req -in "$1.csr" -CA "$2" -CAkey "$3" -CAcreateserial -out "$1.crt" -days 30 -extfile "$1.ext" >/dev/null 2>&1
}
mk_client client "$CERTS/ca.pem" "$CERTS/ca.key" zapclient
openssl req -x509 -newkey rsa:2048 -nodes -keyout rogue_ca.key -out rogue_ca.pem -days 30 -subj "/CN=rogue-ca" -addext "basicConstraints=critical,CA:TRUE" -addext "keyUsage=critical,keyCertSign" >/dev/null 2>&1
mk_client rogue rogue_ca.pem rogue_ca.key zapclient
CA="$CERTS/ca.pem"; SRVC="$CERTS/srv.crt"; SRVK="$CERTS/srv.key"
chmod 600 client.key rogue.key
: > "$T/conns"

# ---------------------------------------------------------------------------------------------------------------- postgres
tls_pg() {
  PGP=55442; B="$E/env/bin"
  "$B/initdb" -D "$T/pg" -A trust -U zap >/dev/null 2>&1 || { echo "TLS pg SKIPPED (initdb)"; return; }
  cp "$SRVC" "$T/pg/server.crt"; cp "$SRVK" "$T/pg/server.key"; cp "$CA" "$T/pg/root.crt"; chmod 600 "$T/pg/server.key"
  printf "ssl = on\nssl_ca_file = 'root.crt'\nport = %s\nlisten_addresses = '127.0.0.1'\nunix_socket_directories = '%s'\n" "$PGP" "$T" >> "$T/pg/postgresql.conf"
  printf "local all all trust\nhostssl all zapclient 127.0.0.1/32 cert clientcert=verify-full\nhostssl all zap 127.0.0.1/32 trust\nhost all all 127.0.0.1/32 reject\n" > "$T/pg/pg_hba.conf"
  "$B/pg_ctl" -D "$T/pg" -l "$T/pg.log" -w start >/dev/null 2>&1 || { echo "TLS pg SKIPPED (start)"; return; }
  "$B/psql" -h "$T" -p $PGP -U zap -d postgres -Atc "CREATE USER zapclient" -c "CREATE DATABASE e2e OWNER zapclient" >/dev/null 2>&1
  PIDS="$PIDS $(head -1 "$T/pg/postmaster.pid")"
  cat >> "$T/conns" <<EOF
pg_vf_noca|postgres|localhost|$PGP|e2e|zap|||tls=verify-full
pg_vf_ca|postgres|localhost|$PGP|e2e|zap|||tls=verify-full;ca=$CA
pg_vf_rogue|postgres|localhost|$PGP|e2e|zap|||tls=verify-full;ca=$T/rogue_ca.pem
pg_mtls_none|postgres|localhost|$PGP|e2e|zapclient|||tls=verify-full;ca=$CA
pg_mtls_ok|postgres|localhost|$PGP|e2e|zapclient|||tls=verify-full;ca=$CA;cert=$T/client.crt;key=$T/client.key
pg_mtls_rogue|postgres|localhost|$PGP|e2e|zapclient|||tls=verify-full;ca=$CA;cert=$T/rogue.crt;key=$T/rogue.key
EOF
  use pg_vf_noca; o=$(sqlf "SELECT 1"); badj "$o"; ck pg verify_full_rejects_unknown_ca $?
  use pg_vf_ca; o=$(sqlf "SELECT ssl FROM pg_stat_ssl WHERE pid = pg_backend_pid()"); v=$(val "$o" '.result.result[0].ssl'); [ "$v" = t ] || [ "$v" = true ]; ck pg verify_full_with_ca_option $?; [ -n "${TLSDBG:-}" ] && echo "$o" >&2
  use pg_vf_rogue; o=$(sqlf "SELECT 1"); badj "$o"; ck pg verify_full_rejects_wrong_ca_option $?
  use pg_mtls_none; o=$(sqlf "SELECT 1"); badj "$o"; ck pg client_cert_required $?
  use pg_mtls_ok; o=$(sqlf "SELECT ssl, client_dn FROM pg_stat_ssl WHERE pid = pg_backend_pid()"); v=$(val "$o" '.result.result[0].client_dn'); printf '%s' "$v" | grep -q zapclient; ck pg client_cert_accepted $?
  use pg_mtls_rogue; o=$(sqlf "SELECT 1"); badj "$o"; ck pg client_cert_from_rogue_ca_rejected $?
  "$B/pg_ctl" -D "$T/pg" -m fast stop >/dev/null 2>&1; PIDS=""
}

# ---------------------------------------------------------------------------------------------------------------- mysql
tls_my() {
  MYP=53316; B="$E/env/bin"
  "$B/mysqld" --initialize-insecure --datadir="$T/my" --basedir="$E/env" >/dev/null 2>&1 || { echo "TLS my SKIPPED (init)"; return; }
  ( setsid nohup "$B/mysqld" --datadir="$T/my" --basedir="$E/env" --port=$MYP --bind-address=127.0.0.1 --socket="$T/my.sock" --mysqlx=OFF --pid-file="$T/my.pid" \
      --ssl-ca="$CA" --ssl-cert="$SRVC" --ssl-key="$SRVK" >"$T/my.log" 2>&1 & )
  waitport $MYP || { echo "TLS my SKIPPED (start)"; return; }
  sleep 3
  "$B/mysql" -S "$T/my.sock" -u root -e "CREATE DATABASE e2e; CREATE USER 'zapx'@'%' REQUIRE X509; CREATE USER 'zapp'@'%'; GRANT ALL ON e2e.* TO 'zapx'@'%'; GRANT ALL ON e2e.* TO 'zapp'@'%'" >/dev/null 2>&1
  PIDS="$PIDS $(cat "$T/my.pid" 2>/dev/null)"
  cat >> "$T/conns" <<EOF
my_vc_noca|mysql|127.0.0.1|$MYP|e2e|zapp|||tls=verify-ca
my_vc_ca|mysql|127.0.0.1|$MYP|e2e|zapp|||tls=verify-ca;ca=$CA
my_vi_ca|mysql|127.0.0.1|$MYP|e2e|zapp|||tls=verify-full;ca=$CA
my_x509_none|mysql|127.0.0.1|$MYP|e2e|zapx|||tls=verify-ca;ca=$CA
my_x509_ok|mysql|127.0.0.1|$MYP|e2e|zapx|||tls=verify-ca;ca=$CA;cert=$T/client.crt;key=$T/client.key
my_x509_rogue|mysql|127.0.0.1|$MYP|e2e|zapx|||tls=verify-ca;ca=$CA;cert=$T/rogue.crt;key=$T/rogue.key
EOF
  use my_vc_noca; o=$(sqlf "SELECT 1"); badj "$o"; ck my verify_ca_rejects_unknown_ca $?
  use my_vc_ca; o=$(sqlf "SHOW SESSION STATUS LIKE 'Ssl_cipher'"); [ -n "$(val "$o" '.result.result[0].Value // empty')" ]; ck my verify_ca_with_ca_option $?; [ -n "${TLSDBG:-}" ] && echo "$o" >&2
  use my_vi_ca; o=$(sqlf "SHOW SESSION STATUS LIKE 'Ssl_cipher'"); [ -n "$(val "$o" '.result.result[0].Value // empty')" ]; ck my verify_identity_with_ca_option $?
  use my_x509_none; o=$(sqlf "SELECT 1"); badj "$o"; ck my x509_user_needs_client_cert $?
  use my_x509_ok; o=$(sqlf "SHOW SESSION STATUS LIKE 'Ssl_cipher'"); [ -n "$(val "$o" '.result.result[0].Value // empty')" ]; ck my client_cert_accepted $?
  use my_x509_rogue; o=$(sqlf "SELECT 1"); badj "$o"; ck my client_cert_from_rogue_ca_rejected $?
  "$E/env/bin/mysqladmin" -S "$T/my.sock" -u root shutdown >/dev/null 2>&1; PIDS=""
}

# ---------------------------------------------------------------------------------------------------------------- clickhouse
tls_ch() {
  CHB="$E/ch/clickhouse"; [ -x "$CHB" ] || { echo "TLS ch SKIPPED (no clickhouse)"; return; }
  CT=59011; CS=59451; CH=58134; CHS=58454
  mkdir -p "$T/ch"
  ( cd "$T/ch" && setsid nohup "$CHB" server -- --path="$T/ch/" --tcp_port=$CT --http_port=$CH --listen_host=127.0.0.1 --tcp_port_secure=$CS --https_port=$CHS --mysql_port=59012 --postgresql_port=59013 --interserver_http_port=59014 \
      --openSSL.server.certificateFile="$SRVC" --openSSL.server.privateKeyFile="$SRVK" --openSSL.server.caConfig="$CA" --openSSL.server.verificationMode=strict \
      --openSSL.server.loadDefaultCAFile=false --logger.log="$T/ch.log" --logger.errorlog="$T/ch.err" >"$T/ch.out" 2>&1 & )
  waitport $CS || { echo "TLS ch SKIPPED (start)"; return; }
  sleep 2; PIDS="$PIDS $(pgrep -f "tcp_port=$CT" | head -1)"
  cat >> "$T/conns" <<EOF
ch_noca|clickhouse|localhost|$CS|default|default|||tls=verify-ca
ch_nocert|clickhouse|localhost|$CS|default|default|||tls=verify-ca;ca=$CA
ch_ok|clickhouse|localhost|$CS|default|default|||tls=verify-ca;ca=$CA;cert=$T/client.crt;key=$T/client.key
ch_rogue|clickhouse|localhost|$CS|default|default|||tls=verify-ca;ca=$CA;cert=$T/rogue.crt;key=$T/rogue.key
chh_nocert|chhttp|localhost|$CHS|default|default|||tls=verify-ca;ca=$CA
chh_ok|chhttp|localhost|$CHS|default|default|||tls=verify-ca;ca=$CA;cert=$T/client.crt;key=$T/client.key
chh_noca|chhttp|localhost|$CHS|default|default|||tls=verify-ca;cert=$T/client.crt;key=$T/client.key
EOF
  use ch_nocert; o=$(sqlf "SELECT 1"); badj "$o"; ck ch native_strict_server_needs_client_cert $?
  use ch_ok; o=$(sqlf "SELECT 'mtls' AS v"); [ "$(val "$o" '.result.result[0].v')" = mtls ]; ck ch native_client_cert_and_ca $?
  use ch_rogue; o=$(sqlf "SELECT 1"); badj "$o"; ck ch native_client_cert_from_rogue_ca_rejected $?
  use chh_nocert; o=$(sqlf "SELECT 1"); badj "$o"; ck ch https_strict_server_needs_client_cert $?
  use chh_ok; o=$(sqlf "SELECT 'mtls' AS v"); [ "$(val "$o" '.result.result[0].v')" = mtls ]; ck ch https_client_cert_and_ca $?
  use chh_noca; o=$(sqlf "SELECT 1"); badj "$o"; ck ch https_verify_ca_rejects_unknown_ca $?
  pkill -f "tcp_port=$CT" 2>/dev/null; PIDS=""
}

# ---------------------------------------------------------------------------------------------------------------- mongodb
tls_mongo() {
  MG="$E/env2/bin/mongod"; [ -x "$MG" ] || { echo "TLS mongo SKIPPED (no mongod)"; return; }
  MGP=57031; mkdir -p "$T/mg"
  cat "$SRVK" "$SRVC" > "$T/mg_srv.pem"
  setsid nohup "$MG" --dbpath "$T/mg" --port $MGP --bind_ip 127.0.0.1 --tlsMode requireTLS --tlsCertificateKeyFile "$T/mg_srv.pem" --tlsCAFile "$CA" >"$T/mg.log" 2>&1 &
  PIDS="$PIDS $!"; waitport $MGP || { echo "TLS mongo SKIPPED (start)"; return; }
  sleep 2
  cat >> "$T/conns" <<EOF
mg_nocert|mongo|localhost|$MGP|e2edb||||tls=verify-ca;ca=$CA
mg_ok|mongo|localhost|$MGP|e2edb||||tls=verify-ca;ca=$CA;cert=$T/client.crt;key=$T/client.key
mg_noca|mongo|localhost|$MGP|e2edb||||tls=verify-ca;cert=$T/client.crt;key=$T/client.key
mg_rogue|mongo|localhost|$MGP|e2edb||||tls=verify-ca;ca=$CA;cert=$T/rogue.crt;key=$T/rogue.key
EOF
  use mg_nocert; o=$(sqlf "ping"); badj "$o"; ck mongo server_requires_client_cert $?
  use mg_ok; o=$(sqlf "ping"); okj "$o"; ck mongo client_cert_and_ca_accepted $?
  use mg_noca; o=$(sqlf "ping"); badj "$o"; ck mongo verify_ca_rejects_unknown_ca $?
  use mg_rogue; o=$(sqlf "ping"); badj "$o"; ck mongo client_cert_from_rogue_ca_rejected $?
  kill "${PIDS##* }" 2>/dev/null; PIDS=""
}

# ---------------------------------------------------------------------------------------------------------------- sql server
tls_ms() {
  [ -x "$E/mssql/run.sh" ] || { echo "TLS ms SKIPPED (no mssql)"; return; }
  MSP=51533
  mkdir -p "$T/ms"; ln -s "$E/mssql/x" "$T/ms/x"; ln -s "$E/mssql/stub" "$T/ms/stub"
  # first boot of a SQL Server data directory takes minutes (system database upgrade); the initialised one is cached and copied afterwards
  if [ -d "$E/mssql/tlsdata/data" ]; then cp -r "$E/mssql/tlsdata" "$T/ms/data"; else mkdir -p "$T/ms/data"; fi
  cp "$SRVC" "$T/ms/data/srv.crt"; cp "$SRVK" "$T/ms/data/srv.key"
  printf '[telemetry]\ncustomerfeedback = false\n\n[memory]\nmemorylimitmb = 3072\n\n[network]\ntcpport = %s\ntlscert = /var/opt/mssql/srv.crt\ntlskey = /var/opt/mssql/srv.key\ntlsprotocols = 1.2\nforceencryption = 1\n' "$MSP" > "$T/ms/data/mssql.conf"
  cat > "$T/ms/run.sh" <<'RUN'
#!/bin/sh
D="$(cd "$(dirname "$0")" && pwd)"
export LD_LIBRARY_PATH="$D/stub" ACCEPT_EULA=Y MSSQL_PID=Developer MSSQL_TELEMETRY_ENABLED=FALSE MSSQL_SA_PASSWORD='Zap_Str0ng!pw'
exec unshare -Urm sh -c "mount -t tmpfs tmpfs /var/opt && mkdir -p /var/opt/mssql && mount --bind '$D/data' /var/opt/mssql && exec '$D/x/opt/mssql/bin/sqlservr'"
RUN
  chmod +x "$T/ms/run.sh"
  ( cd "$T/ms" && setsid nohup ./run.sh >"$T/ms.out" 2>&1 & )
  for _ in $(seq 1 700); do grep -q 'SQL Server is now ready for client connections' "$T/ms.out" 2>/dev/null && break; sleep 1; done
  grep -q 'ready for client connections' "$T/ms.out" || { echo "TLS ms SKIPPED (first boot did not finish)"; return; }
  sleep 3
  PIDS="$PIDS $(pgrep -f "$T/ms/x/opt/mssql/bin/sqlservr" | tr '\n' ' ')"
  cat >> "$T/conns" <<EOF
ms_noca|mssql|localhost|$MSP||sa|Zap_Str0ng!pw||tls=verify-full
ms_ca|mssql|localhost|$MSP||sa|Zap_Str0ng!pw||tls=verify-full;ca=$CA
ms_rogue|mssql|localhost|$MSP||sa|Zap_Str0ng!pw||tls=verify-full;ca=$T/rogue_ca.pem
EOF
  use ms_noca; o=$(sqlf "SELECT 1 AS v"); badj "$o"; ck ms verify_rejects_unknown_ca $?
  use ms_ca; o=$(sqlf "SELECT encrypt_option AS e FROM sys.dm_exec_connections WHERE session_id = @@SPID"); [ "$(val "$o" '.result.result[0].e')" = TRUE ]; ck ms verify_with_ca_option_encrypted $?
  use ms_rogue; o=$(sqlf "SELECT 1 AS v"); badj "$o"; ck ms verify_rejects_wrong_ca_option $?
  for p in $PIDS; do kill "$p" 2>/dev/null; done; sleep 15; PIDS=""
  [ -d "$E/mssql/tlsdata/data" ] || { mkdir -p "$E/mssql/tlsdata"; ( cd "$T/ms/data" && cp -r data log secrets "$E/mssql/tlsdata/" 2>/dev/null ); }
}

for w in $want; do
  case "$w" in pg) tls_pg ;; my) tls_my ;; ch) tls_ch ;; mongo) tls_mongo ;; ms) tls_ms ;; esac
done
echo "TLS total pass=$PASS fail=$FAILS"
[ "$FAILS" = 0 ]
