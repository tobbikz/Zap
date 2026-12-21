#!/usr/bin/env bash
# Zap Studio 3.x launcher: own-drawn UI (.lyn on Lyn std/gui + std/ui) + Lattice INTENT.
# The product is studio/studio.lyn; this script only does OS chores (gui host build, latticed, env).
#   scripts/zap_studio.sh                real window (needs a display)
#   scripts/zap_studio.sh --headless     no window (scripted smoke: ZAP_STUDIO_SMOKE=/tmp/prefix)
# Env: LYN_ROOT LYN_BIN LAT_HOST LAT_PORT LAT_HOME LAT_DAEMON LAT_INTENT_CLIENT LYN_GUI_DIR
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
pick() { for d in "$@"; do [[ -d "$d" ]] && { echo "$d"; return; }; done; echo "$1"; }
LYN_ROOT="${LYN_ROOT:-$(pick "$HOME/Proyectos/lyn" "$HOME/Projects/lyn")}"
LYNDB="$(pick "$HOME/Proyectos/Lyn-DB" "$HOME/Projects/Lyn-DB")"
LAT_INTENT_CLIENT="${LAT_INTENT_CLIENT:-$LYNDB/tools/intent_tcp_client.py}"
LATTICED="${LAT_DAEMON:-$LYNDB/tools/latticed.py}"
LYN_BIN="${LYN_BIN:-$(command -v lyn || true)}"
[[ -x "$LYN_ROOT/target/debug/lyn" && -z "${LYN_BIN_FORCE_PATH:-}" ]] && LYN_BIN="$LYN_ROOT/target/debug/lyn"
[[ -x "${LYN_BIN:-}" ]] || { echo "lyn not found (set LYN_BIN)" >&2; exit 1; }
HEADLESS=0
[[ "${1:-}" == "--headless" ]] && HEADLESS=1

if [[ "$HEADLESS" == 1 ]]; then
  GUI="$LYN_ROOT/target/lyn_gui_cli_headless"
  [[ -x "$GUI" ]] || bash "$LYN_ROOT/scripts/build_gui.sh" --headless
else
  GUI="$LYN_ROOT/target/lyn_gui_cli"
  [[ -x "$GUI" ]] || bash "$LYN_ROOT/scripts/build_gui.sh"
fi

export LAT_HOST="${LAT_HOST:-127.0.0.1}" LAT_PORT="${LAT_PORT:-17540}" LAT_INTENT_CLIENT
HOME_DB="${LAT_HOME:-${TMPDIR:-/tmp}/zap_studio_lattice}"
daemon_pid=""
if ! python3 "$LAT_INTENT_CLIENT" --host "$LAT_HOST" --port "$LAT_PORT" --kind chat.ping >/dev/null 2>&1; then
  mkdir -p "$HOME_DB"
  python3 "$LATTICED" --port "$LAT_PORT" --home "$HOME_DB" >"${TMPDIR:-/tmp}/zap_studio_latticed.log" 2>&1 &
  daemon_pid=$!
  for _ in $(seq 1 50); do
    python3 "$LAT_INTENT_CLIENT" --host "$LAT_HOST" --port "$LAT_PORT" --kind chat.ping >/dev/null 2>&1 && break
    sleep 0.1
  done
fi

export ZAP_ROOT="$ROOT" LYN_ROOT LYN_GUI_CLI="$GUI"
export LYN_GUI_DIR="${LYN_GUI_DIR:-${XDG_RUNTIME_DIR:-/tmp}/zap_studio_gui}"
"$GUI" --stop "$LYN_GUI_DIR" >/dev/null 2>&1 || true
cleanup() { [[ -n "$daemon_pid" ]] && kill "$daemon_pid" 2>/dev/null || true; "$GUI" --stop "$LYN_GUI_DIR" >/dev/null 2>&1 || true; }
trap cleanup EXIT
"$LYN_BIN" --eval "$ROOT/studio/studio.lyn"
