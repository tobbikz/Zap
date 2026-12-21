#!/usr/bin/env bash
# Headless Zap Studio smoke: studio.lyn drives the headless gui host with sim input against a real latticed
# seeded with a small database (connect -> expand database / schema / table -> double-click table -> grid).
set -euo pipefail
# start from a clean ZAP_* environment so a leftover export in the caller shell cannot change what is tested
for v in $(compgen -e | grep "^ZAP_" || true); do unset "$v"; done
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
export ZAP_STUDIO_SSH="$T/zap_studio_smoke_ssh_$$.sh" ZAP_STUDIO_TYPEF="$T/zap_studio_smoke_typef_$$" ZAP_STUDIO_CACHE="$T/zap_studio_smoke_cache_$$" ZAP_STUDIO_HEALTH_TICKS=12
export ZAP_STUDIO_PERSONA="$T/zap_studio_smoke_persona_$$.toml" ZAP_STUDIO_RECENTT="$T/zap_studio_smoke_recentt_$$" ZAP_STUDIO_THEMES="$T/zap_studio_smoke_themes_$$" ZAP_STUDIO_SYSF="$T/zap_studio_smoke_sysf_$$" ZAP_STUDIO_OAUTH="$T/zap_studio_smoke_oauth_$$" ZAP_STUDIO_OPEN="$T/zap_studio_smoke_open_$$.sh" ZAP_STUDIO_PINS="$T/zap_studio_smoke_pins_$$" BRAIN_CLI="$T/zap_studio_smoke_brain_$$.sh" ZAP_GOOGLE_CLIENT_ID=smoke-client.apps.googleusercontent.com ZAP_SMOKE_REMOTE="$T/zap_studio_smoke_remote_$$.git"
export LYN_GUI_DIR="$T/zap_studio_gui_smoke_$$" ZAP_STUDIO_SMOKE="$T/zap_studio_smoke"
rm -rf "$LAT_HOME" "$ZAP_STUDIO_SMOKE"_*.png
mkdir -p "$LAT_HOME" "$ZAP_STUDIO_ROOT"
printf '#!/bin/sh\nprintf "%%s\\n" "$1" > "%s.url"\n' "$ZAP_STUDIO_OPEN" > "$ZAP_STUDIO_OPEN"; chmod +x "$ZAP_STUDIO_OPEN"
printf '#!/bin/sh\necho "stub brain answer: $*"\n' > "$BRAIN_CLI"; chmod +x "$BRAIN_CLI"
mkdir -p "$ZAP_STUDIO_THEMES"; printf 'extends = "light"\n[colors]\naccent = "#c2410c"\nbg = "#fffaf0"\n' > "$ZAP_STUDIO_THEMES/mine.toml"
git init -q --bare "$ZAP_SMOKE_REMOTE"; mkdir -p "$ZAP_STUDIO_QUERIES"; git init -q "$ZAP_STUDIO_QUERIES"; git -C "$ZAP_STUDIO_QUERIES" remote add origin "$ZAP_SMOKE_REMOTE"; git -C "$ZAP_STUDIO_QUERIES" config user.email smoke@zap; git -C "$ZAP_STUDIO_QUERIES" config user.name smoke; git -C "$ZAP_STUDIO_QUERIES" config push.autoSetupRemote true
printf '#!/bin/sh\ncp "$1" "%s.last"\n' "$ZAP_STUDIO_TERM" > "$ZAP_STUDIO_TERM"; chmod +x "$ZAP_STUDIO_TERM"
printf '[[session]]\nid="lab"\nname="Lab"\nkind="ssh"\nhost="10.0.0.5"\nuser="ops"\nport=2222\n' > "$ZAP_STUDIO_SESSIONS"
(cd "$ZAP_STUDIO_ROOT" && git init -q . && printf 'select 1;\n' > a.sql && git add -A && git -c user.email=smoke@zap -c user.name=smoke commit -qm init && printf 'select 2;\n' > b.sql; printf '#include <stdio.h>\nint main(void){ int x = "s"; return 0; }\n' > t.c)
printf '#!/bin/sh\nwhile [ $# -gt 0 ]; do [ "$1" = -L ] && spec=$2; shift; done\nexec python3 -m http.server "${spec%%%%:*}" --bind 127.0.0.1 >/dev/null 2>&1\n' > "$ZAP_STUDIO_SSH"; chmod +x "$ZAP_STUDIO_SSH"
printf 'create table restored_t(a integer);\ninsert into restored_t values(7);\n' > "${ZAP_STUDIO_SMOKE}_restore.sql"
printf 'a,b\n1,x\n' > "${ZAP_STUDIO_SMOKE}_golden.csv"
# connection options: tunnel + TLS + role through fake psql / mysql / ssh on PATH
SC="$T/zap_studio_smoke_opts_$$"; mkdir -p "$SC/bin"
printf '#!/bin/sh\necho "PGSSLMODE=$PGSSLMODE $*" > "%s/psql.args"\nprintf "ok\\n1\\n"\n' "$SC" > "$SC/bin/psql"
printf '#!/bin/sh\necho "$*" > "%s/mysql.args"\nprintf "ok\\n1\\n"\n' "$SC" > "$SC/bin/mysql"
chmod +x "$SC/bin/psql" "$SC/bin/mysql"
printf 'pgx|postgres|db.internal|5432|app|u|pw||tls=require;role=viewer;ssh=-p 2222 me@bastion\nmyx|mysql|db2|3306|app|u|pw||tls=verify-ca\n' > "$SC/conns"
python3 "$LYNDB/tools/latticed.py" --port "$LAT_PORT" --home "$LAT_HOME" >"$T/zap_studio_smoke_latticed.log" 2>&1 &
dpid=$!
trap 'rm -rf "$ZAP_STUDIO_PERSONA" "$ZAP_STUDIO_RECENTT" "$ZAP_STUDIO_THEMES" "$ZAP_STUDIO_SYSF" "$ZAP_STUDIO_OAUTH" "$ZAP_STUDIO_OPEN" "$ZAP_STUDIO_OPEN.url" "$ZAP_STUDIO_PINS" "$BRAIN_CLI" "$ZAP_SMOKE_REMOTE"; "${LYN_BIN:-lyn}" --eval "$ROOT/studio/bridge.lyn" call shutdown >/dev/null 2>&1; rm -f "$ZAP_STUDIO_BRIDGE"; kill $dpid 2>/dev/null || true; rm -rf "$ZAP_STUDIO_TYPEF" "$ZAP_STUDIO_CACHE" "$ZAP_STUDIO_SSH" "${ZAP_STUDIO_SMOKE}_golden.csv" "${ZAP_STUDIO_SMOKE}_restore.sql" "${ZAP_STUDIO_SMOKE}_dump.sql" "${ZAP_STUDIO_SMOKE}_pack" "$ZAP_STUDIO_TX" "$ZAP_STUDIO_QUERIES" "$ZAP_STUDIO_ROOT" "$ZAP_STUDIO_PLUGINS" "$ZAP_STUDIO_AGENTS" "$ZAP_STUDIO_SESSIONS" "$ZAP_STUDIO_RECENT" "$ZAP_STUDIO_BOOKMARKS" "$ZAP_STUDIO_KEYMAP" "$ZAP_STUDIO_SESS" "$ZAP_STUDIO_TERM" "$ZAP_STUDIO_TERM.last" "$LAT_HOME" "$LYN_GUI_DIR" "$ZAP_STUDIO_HIST" "$ZAP_STUDIO_CFG" "$ZAP_STUDIO_CONNS" "$ZAP_STUDIO_ACTIVE" "$ZAP_SMOKE_SQLITE" "$ZAP_STUDIO_SNIPPETS" "$ZAP_STUDIO_AUDIT" "$ZAP_DG_ROOT"' EXIT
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
ST="$ST
$(ZAP_ROOT="$ROOT" LYN_ROOT="${LYN_ROOT:-$HOME/Projects/lyn}" lyn --eval "$ROOT/studio/selftest_cf.lyn")"
for k in blank code first second tail nosemi count nth tableof wstart suggest fmt cmdk cmdall lit litnum params seed pget subst substerr page pagelim limonly droprows size drop delnowhere delwhere sel maskmail masknum maskgrid csv json ins ddl stats fixed fixedneg unfixed erh erpos erfind sdiff km rec tq coll blank2 setcell droplast paste dump md ro1 ro2 ro3 ro4 ro5 mk1 mk2 mk3 opts3 opts4 pg0 pg1 pg3 pg4 pg5 pg6 pg6b pg6c pg7; do grep -q "SELFTEST $k=ok" <<<"$ST" || { echo "selftest $k failed"; exit 1; }; done
OUT="$("${LYN_BIN:-lyn}" --eval "$ROOT/studio/start.lyn" --headless 2>&1)" || { printf "%s\n" "$OUT" | tail -15; exit 1; }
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
for a in 'term=1' 'lsp=started clangd' 'lsp_diag=1' 'nvim=2' 'dap=1' 'md=copied results as Markdown' 'ro=1' 'ro_block=1' 'mkobj=1' 'mig_pending=1' 'mig_dry=1' 'mig_still_pending=1' 'mig_apply=1' 'mig_applied=1' 'qsave=1' 'help=1' 'packx=1' 'packi=1' 'record=1' 'rec_tab=6' 'tfilter=SELECT * FROM users WHERE id > 1 LIMIT 200;' 'gendel=1' 'genins=1' 'ck=1' 'dump=copied results as a SQL dump (CREATE TABLE + INSERTs)' 'coll_nt=1' 'txm=1' 'txm_off=0' 'tx_rolled=0' 'tx_committed=1' 'stg=1' 'staged=1' 'pend_sql=1' 'pend_apply=applied' 'npend_after=0' 'nullstage=1' 'pend3=3' 'undo=2' 'paste=3' 'discard=0' 'tb_begin=1' 'tb_commit=0' 'dba_maint=1' 'dba_rust=1' 'dba_lineage=1' 'dba_fan=1' 'dba_diag=1' 'dba_kill=1' 'dba_cdc=1' 'dba_quality=1' 'dba_golden=1' 'dba_pack=1' 'dba_tunnel=1' 'dba_tlist=1' 'dba_tclose=1' 'dba_view_rows=7' 'dba_tree=1' 'dba_timing=1' 'dba_trange=1' 'dba_dump=1' 'dba_restore=1' 'conn_role_saved=1' 'tabpin=1' 'tabunpin=0' 'tabname=Orders' 'typef_views=views' 'typef_all=all' 'ck_share=2' 'qfolder=1' 'health_auto=1' 'health_off=0' 'cache_clear=schema cache cleared'; do grep -qF "SMOKE $a" <<<"$OUT" || { echo "smoke $a missing"; exit 1; }; done
for k in studio output toolbar record menu ac multi hist pal toast collapsed light params destr mask conn sqlite chart er; do test -s "${ZAP_STUDIO_SMOKE}_$k.png"; done
test -s "${ZAP_STUDIO_SMOKE}_pack/result.csv" && test -s "${ZAP_STUDIO_SMOKE}_pack/README.txt" && test -s "${ZAP_STUDIO_SMOKE}_pack/result.sql"
grep -q "CREATE TABLE" "${ZAP_STUDIO_SMOKE}_dump.sql"
[ "$(sqlite3 "$ZAP_SMOKE_SQLITE" "select a from restored_t")" = 7 ]
pgx() { ZAP_STUDIO_CONNS="$SC/conns" ZAP_STUDIO_ACTIVE="$SC/active" PATH="$SC/bin:$PATH" "${LYN_BIN:-lyn}" --eval "$ROOT/studio/db.lyn" "$@"; }
echo pgx > "$SC/active"
[ "$(pgx conn_role)" = viewer ]
pgx status >/dev/null
grep -q 'PGSSLMODE=require -h 127.0.0.1 -p [0-9]* -U u -d app' "$SC/psql.args"
"${LYN_BIN:-lyn}" --eval "$ROOT/studio/bridge.lyn" call list | grep -q '^tun_'
echo myx > "$SC/active"; pgx status >/dev/null
grep -q -- '--ssl-mode=VERIFY_CA -h db2 -P 3306' "$SC/mysql.args"
[ "$(pgx conn_role)" = admin ]
pgx conn_list | grep -q 'pgx|postgres|db.internal|5432|app|u||0|tls=require;role=viewer;ssh=-p 2222 me@bastion' || pgx conn_list | grep -q '|tls=require;role=viewer;ssh=-p 2222 me@bastion'
rm -rf "$SC"
"${LYN_BIN:-lyn}" --eval "$ROOT/studio/db.lyn" tables main >/dev/null; ls "$ZAP_STUDIO_CACHE"/tables.* >/dev/null
# batch 3 (finish-everything): assertions are appended here
for a in 'job_running=1' 'job_cancelled=1' 'job_idle=0'; do grep -qF "SMOKE $a" <<<"$OUT" || { echo "smoke $a missing"; exit 1; }; done
# batch 4 (migrated DBA surface)
for k in alt1 alt2 alt3 alt4 alt5 alt6 des1 des2 des3 tor strip sin1 sin2 cf1 cf2 cf3 cf4 cf5 cf6 cf7 nthe nthoor row1 row2 pp find chain col1 col2 col3 col4 km1 km2 km3 kv box1 box2; do grep -q "SELFTEST $k=ok" <<<"$ST" || { echo "selftest $k failed"; exit 1; }; done
for a in 'cf_fk=1' 'jump_path=main.main.users' 'strip= table | main.main.users' 'structure=1' 'props=1' 'ddl_view=1' 'alter_add=1' 'alter_rename=1' 'drop_confirm=m' 'alter_drop=1' 'trunc_confirm=m' 'cf_open=f' 'cf_cols=3' 'cf_created=1' 'droptbl_confirm=m' 'droptbl=1' 'data_compare=1' 'sysobj=on' 'jump_sel=main.main.orders' 'conn_dup=' 'fanout=1' 'bm_edit=select 42 as answer' 'bm_n=2' 'bm_del=1' 'wide_cell=w' 'persona=1' 'quit_warn=m' 'quit_go=1' 'theme=2:mine' 'theme_back=0' 'chord_pending=alt+g' 'chord=1' 'brain=1' 'explain_boxes=1' 'chart_pie=3' 'chart_hist=4' 'oauth_open=opened OAuth (bigquery)'; do grep -qF "SMOKE $a" <<<"$OUT" || { echo "smoke $a missing"; exit 1; }; done
grep -qF 'CREATE TABLE "smoke_t"' <<<"$OUT" || grep -q 'SMOKE cf_sql=.*CREATE TABLE' <<<"$OUT"
grep -q 'SMOKE dirty_marks=|0\.[0-9]*|$' <<<"$OUT"
rb=$(grep -o 'SMOKE rows_before=[0-9]*' <<<"$OUT" | cut -d= -f2)
[ "$(grep -o 'SMOKE newrow_rows=[0-9]*' <<<"$OUT" | cut -d= -f2)" = "$((rb + 1))" ]
grep -q "SMOKE newrow_marks=.*|i$rb|" <<<"$OUT"
grep -q 'SMOKE newrow_sql=INSERT INTO users .*VALUES (NULL' <<<"$OUT"
[ "$(grep -o 'SMOKE undo_rows=[0-9]*' <<<"$OUT" | cut -d= -f2)" = "$rb" ]
[ "$(grep -o 'SMOKE sort_rows=[0-9]*' <<<"$OUT" | cut -d= -f2)" = "$((rb + 1))" ]
grep -q 'SMOKE sort_sc=name' <<<"$OUT"
grep -q 'SMOKE sort_marks=|[0-9]*\.1|i[0-9]*|$' <<<"$OUT"
grep -q 'SMOKE sort_last=NULL' <<<"$OUT"
grep -q 'SMOKE undo_marks=|0\.[0-9]*|$' <<<"$OUT"
grep -q 'SMOKE discard_marks=|$' <<<"$OUT"
grep -q 'SMOKE names=name' <<<"$OUT"
grep -q 'SMOKE sync_push=' <<<"$OUT"
git -C "$ZAP_SMOKE_REMOTE" log --oneline 2>/dev/null | grep -q 'queries: sync'
test -s "$ZAP_STUDIO_ROOT/bi_export/result.csv"
test -s "$ZAP_STUDIO_PERSONA"
grep -q '^demo_copy|' "$ZAP_STUDIO_CONNS"
grep -q '^demo$' "$ZAP_STUDIO_PINS"
grep -q 'BIGQUERY_ACCESS_TOKEN=tok-smoke-123' "$ZAP_STUDIO_OAUTH"
grep -q 'smoke-client.apps.googleusercontent.com' "$ZAP_STUDIO_OPEN.url"
[ "$(stat -c %a "$ZAP_STUDIO_OAUTH")" = 600 ]
test -s "${ZAP_STUDIO_SMOKE}_newrow.png" && test -s "${ZAP_STUDIO_SMOKE}_pie.png" && test -s "${ZAP_STUDIO_SMOKE}_hist.png" && test -s "${ZAP_STUDIO_SMOKE}_usertheme.png"
echo "OK zap_studio_smoke (screen: ${ZAP_STUDIO_SMOKE}_studio.png)"
