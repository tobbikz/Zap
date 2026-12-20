#!/usr/bin/env bash
# Headless Zap Studio smoke: studio.lyn drives the headless gui host with sim input against a real latticed
# seeded with a small database (connect -> expand database / schema / table -> double-click table -> grid).
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
pick() { for d in "$@"; do [[ -d "$d" ]] && { echo "$d"; return; }; done; echo "$1"; }
LYNDB="$(pick "$HOME/Proyectos/Lyn-DB" "$HOME/Projects/Lyn-DB")"
T="${TMPDIR:-/tmp}"
export LAT_HOME="$T/zap_studio_smoke_$$" LAT_PORT="${LAT_PORT:-17541}" LAT_HOST=127.0.0.1
export LAT_INTENT_CLIENT="${LAT_INTENT_CLIENT:-$LYNDB/tools/intent_tcp_client.py}"
export ZAP_STUDIO_CFG="$T/zap_studio_smoke_cfg_$$"
export ZAP_STUDIO_HIST="$T/zap_studio_smoke_hist_$$"
export ZAP_STUDIO_CONNS="$T/zap_studio_smoke_conns_$$" ZAP_STUDIO_ACTIVE="$T/zap_studio_smoke_active_$$" ZAP_SMOKE_SQLITE="$T/zap_studio_smoke_$$.db" ZAP_STUDIO_SNIPPETS="$T/zap_studio_smoke_snips_$$" ZAP_STUDIO_AUDIT="$T/zap_studio_smoke_audit_$$" ZAP_DG_ROOT="$T/zap_studio_smoke_dg_$$"
export ZAP_STUDIO_ROOT="$T/zap_studio_smoke_repo_$$" ZAP_STUDIO_PLUGINS="$T/zap_studio_smoke_plug_$$" ZAP_STUDIO_AGENTS="$T/zap_studio_smoke_agents_$$" ZAP_STUDIO_SESSIONS="$T/zap_studio_smoke_sess_$$" ZAP_STUDIO_RECENT="$T/zap_studio_smoke_recent_$$" ZAP_STUDIO_BOOKMARKS="$T/zap_studio_smoke_bm_$$" ZAP_STUDIO_KEYMAP="$T/zap_studio_smoke_km_$$" ZAP_STUDIO_SESS="$T/zap_studio_smoke_session_$$" ZAP_STUDIO_TERM="$T/zap_studio_smoke_term_$$.sh" ZAP_STUDIO_TX="$T/zap_studio_smoke_tx_$$" ZAP_STUDIO_QUERIES="$T/zap_studio_smoke_queries_$$" ZAP_STUDIO_SHELL=sh ZAP_STUDIO_BRIDGE="$T/zap_studio_smoke_bridge_$$.sock"
export ZAP_STUDIO_SSH="$T/zap_studio_smoke_ssh_$$.sh"
export LYN_GUI_DIR="$T/zap_studio_gui_smoke_$$" ZAP_STUDIO_SMOKE="$T/zap_studio_smoke"
rm -rf "$LAT_HOME" "$ZAP_STUDIO_SMOKE"_*.png
mkdir -p "$LAT_HOME" "$ZAP_STUDIO_ROOT"
printf '#!/bin/sh\ncp "$1" "%s.last"\n' "$ZAP_STUDIO_TERM" > "$ZAP_STUDIO_TERM"; chmod +x "$ZAP_STUDIO_TERM"
printf '[[session]]\nid="lab"\nname="Lab"\nkind="ssh"\nhost="10.0.0.5"\nuser="ops"\nport=2222\n' > "$ZAP_STUDIO_SESSIONS"
(cd "$ZAP_STUDIO_ROOT" && git init -q . && printf 'select 1;\n' > a.sql && git add -A && git -c user.email=smoke@zap -c user.name=smoke commit -qm init && printf 'select 2;\n' > b.sql; printf '#include <stdio.h>\nint main(void){ int x = "s"; return 0; }\n' > t.c)
printf '#!/bin/sh\nwhile [ $# -gt 0 ]; do [ "$1" = -L ] && spec=$2; shift; done\nexec python3 -m http.server "${spec%%%%:*}" --bind 127.0.0.1 >/dev/null 2>&1\n' > "$ZAP_STUDIO_SSH"; chmod +x "$ZAP_STUDIO_SSH"
printf 'create table restored_t(a integer);\ninsert into restored_t values(7);\n' > "${ZAP_STUDIO_SMOKE}_restore.sql"
printf 'a,b\n1,x\n' > "${ZAP_STUDIO_SMOKE}_golden.csv"
python3 "$LYNDB/tools/latticed.py" --port "$LAT_PORT" --home "$LAT_HOME" >"$T/zap_studio_smoke_latticed.log" 2>&1 &
dpid=$!
trap 'python3 "$ROOT/studio/bridge.py" call shutdown >/dev/null 2>&1; rm -f "$ZAP_STUDIO_BRIDGE"; kill $dpid 2>/dev/null || true; rm -rf "$ZAP_STUDIO_SSH" "${ZAP_STUDIO_SMOKE}_golden.csv" "${ZAP_STUDIO_SMOKE}_restore.sql" "${ZAP_STUDIO_SMOKE}_dump.sql" "${ZAP_STUDIO_SMOKE}_pack" "$ZAP_STUDIO_TX" "$ZAP_STUDIO_QUERIES" "$ZAP_STUDIO_ROOT" "$ZAP_STUDIO_PLUGINS" "$ZAP_STUDIO_AGENTS" "$ZAP_STUDIO_SESSIONS" "$ZAP_STUDIO_RECENT" "$ZAP_STUDIO_BOOKMARKS" "$ZAP_STUDIO_KEYMAP" "$ZAP_STUDIO_SESS" "$ZAP_STUDIO_TERM" "$ZAP_STUDIO_TERM.last" "$LAT_HOME" "$LYN_GUI_DIR" "$ZAP_STUDIO_HIST" "$ZAP_STUDIO_CFG" "$ZAP_STUDIO_CONNS" "$ZAP_STUDIO_ACTIVE" "$ZAP_SMOKE_SQLITE" "$ZAP_STUDIO_SNIPPETS" "$ZAP_STUDIO_AUDIT" "$ZAP_DG_ROOT"' EXIT
for _ in $(seq 1 50); do python3 "$LAT_INTENT_CLIENT" --port "$LAT_PORT" --kind chat.ping >/dev/null 2>&1 && break; sleep 0.1; done
sql() { python3 "$LAT_INTENT_CLIENT" --port "$LAT_PORT" --kind zap.sql --sql "$1" >/dev/null; }
rm -f "$ZAP_SMOKE_SQLITE"
sqlite3 "$ZAP_SMOKE_SQLITE" "create table users(id integer primary key, name text); insert into users values(1,'Ana'),(2,'Bob'); create table orders(id integer primary key, total real); insert into orders values(1,10.5); create table items(id integer, order_id integer references orders(id));"
mkdir -p "$ZAP_DG_ROOT/DataGrip2026/projects/p/.idea"
cat > "$ZAP_DG_ROOT/DataGrip2026/projects/p/.idea/dataSources.xml" <<'XML'
<project><component name="DataSourceManagerImpl"><data-source name="pgdev" uuid="1"><driver-ref>postgresql</driver-ref><jdbc-url>jdbc:postgresql://db.local:5433/appdb</jdbc-url><user-name>app</user-name></data-source></component></project>
XML
sql "CREATE DATABASE shop;"
sql "CREATE TABLE shop.public.users (id i64, name text, email text, score f64);"
sql "INSERT INTO shop.public.users (id,name,email,score) VALUES (1,'Ana','ana@zap.dev',9.5);"
sql "INSERT INTO shop.public.users (id,name,email,score) VALUES (2,'Bob','bob@zap.dev',7.25);"
sql "INSERT INTO shop.public.users (id,name,email,score) VALUES (3,'Chiara','chiara@zap.dev',8);"
ST="$(ZAP_ROOT="$ROOT" LYN_ROOT="${LYN_ROOT:-$HOME/Projects/lyn}" lyn --eval "$ROOT/studio/selftest.lyn")"
for k in blank code first second tail nosemi count nth tableof wstart suggest fmt cmdk cmdall lit litnum params seed pget subst substerr page pagelim limonly droprows size drop delnowhere delwhere sel maskmail masknum maskgrid csv json ins ddl stats fixed fixedneg unfixed erh erpos erfind sdiff km rec tq coll blank2 setcell droplast paste dump md ro1 ro2 ro3 ro4 ro5 mk1 mk2 mk3; do grep -q "SELFTEST $k=ok" <<<"$ST" || { echo "selftest $k failed"; exit 1; }; done
OUT="$(bash "$ROOT/scripts/zap_studio.sh" --headless)"
echo "$OUT"
grep -q 'SMOKE conn=1' <<<"$OUT"
grep -q 'SMOKE rows=3' <<<"$OUT"
grep -q 'SMOKE cols=4' <<<"$OUT"
grep -q 'SMOKE sql=SELECT \* FROM shop.public.users LIMIT 200;' <<<"$OUT"
grep -q 'SMOKE tabs=2/0' <<<"$OUT"
grep -q 'SMOKE edh=170' <<<"$OUT"
grep -q 'SMOKE gx=90' <<<"$OUT"
grep -q 'SMOKE sort_asc=2.Bob' <<<"$OUT"
grep -q 'SMOKE sort_desc=1.Ana' <<<"$OUT"
grep -q 'SMOKE flt_rows=1' <<<"$OUT"
grep -q 'SMOKE clear_rows=3' <<<"$OUT"
grep -q 'SMOKE edit_ok=1' <<<"$OUT"
grep -q 'SMOKE ac=users' <<<"$OUT"
grep -q 'SMOKE ac_text=users' <<<"$OUT"
grep -q 'SMOKE fmt=1' <<<"$OUT"
grep -q 'SMOKE nres=2' <<<"$OUT"
grep -q 'SMOKE hist=3' <<<"$OUT"
grep -q 'SMOKE pal=Format SQL' <<<"$OUT"
grep -q 'SMOKE pal_fmt=1' <<<"$OUT"
grep -q 'SMOKE side_off=0' <<<"$OUT"
grep -q 'SMOKE side_on=1' <<<"$OUT"
grep -q 'SMOKE thm=1' <<<"$OUT"
grep -q 'SMOKE dlg=n' <<<"$OUT"
grep -q 'SMOKE dlg_rows=1' <<<"$OUT"
grep -q 'SMOKE ctest=Connection OK' <<<"$OUT"
grep -q 'SMOKE drv=sqlite' <<<"$OUT"
grep -q 'SMOKE sqlite_tree=2' <<<"$OUT"
grep -q 'SMOKE srows=2' <<<"$OUT"
grep -q 'SMOKE chart_tab=3' <<<"$OUT"
grep -q 'SMOKE er_tab=4' <<<"$OUT"
grep -q 'SMOKE er_lines=4' <<<"$OUT"
grep -q 'SMOKE explain=EXPLAIN QUERY PLAN select' <<<"$OUT"
grep -q 'SMOKE snip=1' <<<"$OUT"
grep -q 'SMOKE dg=DataGrip connections imported: 1' <<<"$OUT"
grep -q 'SMOKE ssql=SELECT .* FROM users LIMIT 200;' <<<"$OUT"
grep -q 'SMOKE pgs=1|50' <<<"$OUT"
grep -q 'SMOKE psz=100' <<<"$OUT"
grep -q 'SMOKE pgrows=3' <<<"$OUT"
grep -q 'SMOKE pm=1' <<<"$OUT"
grep -q 'SMOKE pnrows=1' <<<"$OUT"
grep -q 'SMOKE destr=m' <<<"$OUT"
grep -q 'SMOKE destr_closed=0' <<<"$OUT"
grep -q 'SMOKE copycsv=copied results as CSV' <<<"$OUT"
grep -q 'SMOKE mask=a\*\*\*@zap.dev' <<<"$OUT"
for a in 'git=## master' 'out_tab=5' 'file=select 1;' 'bm=select 42;' 'pm3=3' 'commit=1' 'search=1' 'shell=1' 'agent=launched' 'sess=launched' 'plugin=file=' 'txn_err=1' 'txn_rows=2' 'cmp=-- schema diff' 'cmp_data=1'; do grep -qF "SMOKE $a" <<<"$OUT" || { echo "smoke $a missing"; exit 1; }; done
grep -q 'ssh.*-p 2222.*ops@10.0.0.5' "$ZAP_STUDIO_TERM.last"
test -s "$ZAP_STUDIO_SESS/meta"
for a in 'term=1' 'lsp=started clangd' 'lsp_diag=1' 'nvim=2' 'dap=1' 'md=copied results as Markdown' 'ro=1' 'ro_block=1' 'mkobj=1' 'mig_pending=1' 'mig_dry=1' 'mig_still_pending=1' 'mig_apply=1' 'mig_applied=1' 'qsave=1' 'help=1' 'packx=1' 'packi=1' 'record=1' 'rec_tab=6' 'tfilter=SELECT * FROM users WHERE id > 1 LIMIT 200;' 'gendel=1' 'genins=1' 'ck=1' 'dump=copied results as a SQL dump (CREATE TABLE + INSERTs)' 'coll_nt=1' 'txm=1' 'txm_off=0' 'tx_rolled=0' 'tx_committed=1' 'stg=1' 'staged=1' 'pend_sql=1' 'pend_apply=applied' 'npend_after=0' 'nullstage=1' 'pend3=3' 'undo=2' 'paste=3' 'discard=0' 'tb_begin=1' 'tb_commit=0' 'dba_maint=1' 'dba_rust=1' 'dba_lineage=1' 'dba_fan=1' 'dba_diag=1' 'dba_kill=1' 'dba_cdc=1' 'dba_quality=1' 'dba_golden=1' 'dba_pack=1' 'dba_tunnel=1' 'dba_tlist=1' 'dba_tclose=1' 'dba_view_rows=7' 'dba_tree=1' 'dba_timing=1' 'dba_trange=1' 'dba_dump=1' 'dba_restore=1'; do grep -qF "SMOKE $a" <<<"$OUT" || { echo "smoke $a missing"; exit 1; }; done
for k in studio output toolbar record menu ac multi hist pal toast collapsed light params destr mask conn sqlite chart er; do test -s "${ZAP_STUDIO_SMOKE}_$k.png"; done
test -s "${ZAP_STUDIO_SMOKE}_pack/result.csv" && test -s "${ZAP_STUDIO_SMOKE}_pack/README.txt" && test -s "${ZAP_STUDIO_SMOKE}_pack/result.sql"
grep -q "CREATE TABLE" "${ZAP_STUDIO_SMOKE}_dump.sql"
[ "$(sqlite3 "$ZAP_SMOKE_SQLITE" "select a from restored_t")" = 7 ]
echo "OK zap_studio_smoke (screen: ${ZAP_STUDIO_SMOKE}_studio.png)"
