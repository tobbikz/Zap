#!/usr/bin/env bash
# Zap Studio 3.x — lyn-gui shell + Lattice INTENT (SSOT: studio/)
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
LYN_ROOT="${LYN_ROOT:-$HOME/Projects/lyn}"
CLI="${LYN_GUI_CLI:-$LYN_ROOT/target/lyn_gui_cli}"
INTENT="${LAT_INTENT_CLIENT:-$HOME/Projects/Lyn-DB/tools/intent_tcp_client.py}"
LATTICED="${LAT_DAEMON:-$HOME/Projects/Lyn-DB/tools/latticed.py}"
HOST="${LAT_HOST:-127.0.0.1}"
PORT="${LAT_PORT:-17540}"
SOCK="${LYN_GUI_SOCK:-${TMPDIR:-/tmp}/zap_studio_gui.sock}"
HOME_DB="${LAT_HOME:-${TMPDIR:-/tmp}/zap_studio_lattice}"

[[ -x "$CLI" ]] || bash "$LYN_ROOT/scripts/build_gui.sh"

gui_send() {
  printf '%s\n' "$1" | "$CLI" --send "$SOCK"
}

gui_id() {
  gui_send "$1" | python3 -c 'import sys,json
print(json.loads(sys.stdin.read().strip().splitlines()[-1]).get("id",0))'
}

gui_text() {
  gui_send "$1" | python3 -c 'import sys,json
print(json.loads(sys.stdin.read().strip().splitlines()[-1]).get("text",""))'
}

need_latticed=1
if python3 "$INTENT" --host "$HOST" --port "$PORT" --kind chat.ping >/dev/null 2>&1; then
  need_latticed=0
fi

daemon_pid=""
if [[ "$need_latticed" -eq 1 ]]; then
  mkdir -p "$HOME_DB"
  python3 "$LATTICED" --port "$PORT" --home "$HOME_DB" >/tmp/zap_studio_latticed.log 2>&1 &
  daemon_pid=$!
  for _ in $(seq 1 50); do
    python3 "$INTENT" --host "$HOST" --port "$PORT" --kind chat.ping >/dev/null 2>&1 && break
    sleep 0.1
  done
fi

rm -f "$SOCK"
if [[ "${ZAP_STUDIO_DUMP:-}" == "1" ]]; then
  export LYN_GUI=dump
else
  unset LYN_GUI || true
fi
"$CLI" --serve "$SOCK" >/tmp/zap_studio_gui.log 2>&1 &
gui_pid=$!
cleanup() {
  kill "$gui_pid" 2>/dev/null || true
  [[ -n "${daemon_pid}" ]] && kill "$daemon_pid" 2>/dev/null || true
  rm -f "$SOCK"
}
trap cleanup EXIT

for _ in $(seq 1 50); do
  [[ -S "$SOCK" ]] && break
  sleep 0.05
done
[[ -S "$SOCK" ]] || { echo "gui sock failed"; cat /tmp/zap_studio_gui.log; exit 1; }

gui_id '{"op":"window_open","title":"Zap Studio","w":1380,"h":900}' >/dev/null
THEME_JSON=$(python3 -c 'import json,pathlib; print(json.dumps(pathlib.Path("'"$ROOT"'/studio/theme.css").read_text()))')
gui_send "{\"op\":\"style\",\"css\":$THEME_JSON}" >/dev/null

# Large title first (iOS large-title pattern)
LAB=$(gui_id '{"op":"label","parent":0,"text":"Zap Studio"}')
gui_send "{\"op\":\"add_class\",\"id\":$LAB,\"class\":\"brand\"}" >/dev/null

TB=$(gui_id '{"op":"toolbar","parent":0}')
BID_CONN=$(gui_id "{\"op\":\"tool_button\",\"parent\":$TB,\"text\":\"Connect\"}")
BID_RUN=$(gui_id "{\"op\":\"tool_button\",\"parent\":$TB,\"text\":\"Run SQL\"}")
gui_send "{\"op\":\"add_class\",\"id\":$BID_RUN,\"class\":\"primary\"}" >/dev/null

MB=$(gui_id '{"op":"menubar","parent":0}')
MFILE=$(gui_id "{\"op\":\"menu\",\"parent\":$MB,\"text\":\"File\"}")
MID_OPEN=$(gui_id "{\"op\":\"menu_item\",\"parent\":$MFILE,\"text\":\"Open SQL\"}")
MID_QUIT=$(gui_id "{\"op\":\"menu_item\",\"parent\":$MFILE,\"text\":\"Quit\"}")
MQ=$(gui_id "{\"op\":\"menu\",\"parent\":$MB,\"text\":\"Query\"}")
MID_RUN=$(gui_id "{\"op\":\"menu_item\",\"parent\":$MQ,\"text\":\"Run\"}")
ML=$(gui_id "{\"op\":\"menu\",\"parent\":$MB,\"text\":\"Lattice\"}")
MID_CONN=$(gui_id "{\"op\":\"menu_item\",\"parent\":$ML,\"text\":\"Connect\"}")

PAN=$(gui_id '{"op":"paned","parent":0,"horizontal":1}')
LEFT=$(gui_id "{\"op\":\"paned_box\",\"parent\":$PAN,\"which\":0}")
gui_send "{\"op\":\"add_class\",\"id\":$LEFT,\"class\":\"sidebar\"}" >/dev/null
TREE=$(gui_id "{\"op\":\"tree\",\"parent\":$LEFT,\"columns\":\"Databases\"}")
N1=$(gui_id "{\"op\":\"tree_add\",\"id\":$TREE,\"parent_row\":-1,\"row\":\"lattice\"}")
N2=$(gui_id "{\"op\":\"tree_add\",\"id\":$TREE,\"parent_row\":$N1,\"row\":\"schemas\"}")
gui_id "{\"op\":\"tree_add\",\"id\":$TREE,\"parent_row\":$N2,\"row\":\"public\"}" >/dev/null

RIGHT=$(gui_id "{\"op\":\"paned_box\",\"parent\":$PAN,\"which\":1}")
gui_send "{\"op\":\"add_class\",\"id\":$RIGHT,\"class\":\"surface\"}" >/dev/null
NB=$(gui_id "{\"op\":\"notebook\",\"parent\":$RIGHT}")
TAB_SQL=$(gui_id "{\"op\":\"tab\",\"parent\":$NB,\"text\":\"SQL\"}")
SQL=$(gui_id "{\"op\":\"text\",\"parent\":$TAB_SQL}")
gui_send "{\"op\":\"set_text\",\"id\":$SQL,\"text\":\"SHOW METRICS;\"}" >/dev/null
TAB_RES=$(gui_id "{\"op\":\"tab\",\"parent\":$NB,\"text\":\"Result\"}")
GRID=$(gui_id "{\"op\":\"table\",\"parent\":$TAB_RES,\"columns\":\"col,value\"}")
gui_id "{\"op\":\"check\",\"parent\":$RIGHT,\"text\":\"Autocommit\",\"checked\":1}" >/dev/null
gui_id "{\"op\":\"combo\",\"parent\":$RIGHT,\"items\":\"lattice,postgres,sqlite\"}" >/dev/null
PROG=$(gui_id '{"op":"progress","parent":0}')
STAT=$(gui_id '{"op":"status","parent":0,"text":"Not connected"}')

fill_grid_from_intent() {
  local out="$1"
  python3 - "$GRID" "$CLI" "$SOCK" "$out" <<'PY'
import json, sys, subprocess
grid, cli, sock, out = int(sys.argv[1]), sys.argv[2], sys.argv[3], sys.argv[4]

def send(obj):
    subprocess.run([cli, "--send", sock], input=json.dumps(obj) + "\n", text=True, capture_output=True)

send({"op": "table_clear", "id": grid})
try:
    j = json.loads(out)
except Exception:
    send({"op": "table_add_row", "id": grid, "row": "error,bad json"})
    raise SystemExit(0)
if j.get("ok") is False:
    err = str(j.get("error", "fail")).replace(",", " ")[:80]
    send({"op": "table_add_row", "id": grid, "row": f"error,{err}"})
    raise SystemExit(0)
res = j.get("result", j)
rows = None
if isinstance(res, dict) and isinstance(res.get("result"), list):
    rows = res["result"]
elif isinstance(res, list):
    rows = res
if rows and isinstance(rows[0], dict):
    for row in rows[:40]:
        for k, v in row.items():
            send({"op": "table_add_row", "id": grid, "row": f"{str(k).replace(',',' ')},{str(v).replace(',',' ')[:60]}"})
else:
    send({"op": "table_add_row", "id": grid, "row": f"ok,{str(res)[:100].replace(',',' ')}"})
PY
}

do_connect() {
  gui_send "{\"op\":\"progress_set\",\"id\":$PROG,\"frac\":0.3}" >/dev/null
  if out=$(python3 "$INTENT" --host "$HOST" --port "$PORT" --kind chat.ping 2>/dev/null); then
    python3 "$INTENT" --host "$HOST" --port "$PORT" --kind zap.status >/dev/null 2>&1 || true
    gui_send "{\"op\":\"set_text\",\"id\":$STAT,\"text\":\"connected · $HOST:$PORT\"}" >/dev/null
    gui_send "{\"op\":\"table_clear\",\"id\":$GRID}" >/dev/null
    gui_send "{\"op\":\"table_add_row\",\"id\":$GRID,\"row\":\"ping,ok\"}" >/dev/null
    gui_send "{\"op\":\"progress_set\",\"id\":$PROG,\"frac\":1.0}" >/dev/null
  else
    gui_send "{\"op\":\"set_text\",\"id\":$STAT,\"text\":\"connect failed · latticed :$PORT\"}" >/dev/null
    gui_send "{\"op\":\"progress_set\",\"id\":$PROG,\"frac\":0.0}" >/dev/null
  fi
}

do_run() {
  gui_send "{\"op\":\"progress_set\",\"id\":$PROG,\"frac\":0.2}" >/dev/null
  sql=$(gui_text "{\"op\":\"get_text\",\"id\":$SQL}")
  stmt=$(printf '%s' "$sql" | python3 -c 'import sys
s=sys.stdin.read()
parts=[]
for chunk in s.split(";"):
  lines=[ln for ln in chunk.splitlines() if not ln.strip().startswith("--")]
  t="\n".join(lines).strip()
  if t: parts.append(t)
print(parts[0] if parts else s.strip())')
  gui_send "{\"op\":\"set_text\",\"id\":$STAT,\"text\":\"running…\"}" >/dev/null
  if out=$(python3 "$INTENT" --host "$HOST" --port "$PORT" --kind zap.sql --sql "$stmt" 2>/dev/null); then
    fill_grid_from_intent "$out"
    gui_send "{\"op\":\"set_text\",\"id\":$STAT,\"text\":\"query ok\"}" >/dev/null
    gui_send "{\"op\":\"progress_set\",\"id\":$PROG,\"frac\":1.0}" >/dev/null
  else
    gui_send "{\"op\":\"table_clear\",\"id\":$GRID}" >/dev/null
    gui_send "{\"op\":\"table_add_row\",\"id\":$GRID,\"row\":\"error,sql failed\"}" >/dev/null
    gui_send "{\"op\":\"set_text\",\"id\":$STAT,\"text\":\"query failed\"}" >/dev/null
    gui_send "{\"op\":\"progress_set\",\"id\":$PROG,\"frac\":0.0}" >/dev/null
  fi
}

echo "Zap Studio ready · gui=$SOCK · lattice=$HOST:$PORT" >&2

if [[ "${ZAP_STUDIO_DUMP:-}" == "1" ]]; then
  do_connect
  do_run
  gui_send '{"op":"quit"}' >/dev/null || true
  echo "OK zap studio dump pass"
  exit 0
fi

while true; do
  poll=$(gui_send '{"op":"poll"}' || true)
  [[ -z "$poll" ]] && break
  mapfile -t actions < <(printf '%s' "$poll" | python3 -c 'import sys,json
try:
  j=json.loads(sys.stdin.read().strip().splitlines()[-1])
except Exception:
  raise SystemExit
if not j.get("live",0):
  print("QUIT")
  raise SystemExit
for e in j.get("events") or []:
  if e.get("type")=="clicked":
    print(e.get("id"))
')
  for eid in "${actions[@]:-}"; do
    [[ -z "$eid" ]] && continue
    if [[ "$eid" == "QUIT" ]]; then
      exit 0
    fi
    case "$eid" in
      "$BID_CONN"|"$MID_CONN") do_connect ;;
      "$BID_RUN"|"$MID_RUN") do_run ;;
      "$MID_QUIT") gui_send '{"op":"quit"}' >/dev/null; exit 0 ;;
      "$MID_OPEN")
        path=$(gui_text '{"op":"file_open","title":"Open SQL"}')
        if [[ -n "$path" && -f "$path" ]]; then
          body=$(python3 -c 'import json,sys; print(json.dumps(open(sys.argv[1]).read()))' "$path")
          gui_send "{\"op\":\"set_text\",\"id\":$SQL,\"text\":$body}" >/dev/null
        fi
        ;;
    esac
  done
  sleep 0.05
done
