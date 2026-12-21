#!/usr/bin/env bash
# Window move / resize, driven by a REAL pointer grab (not the user's session).
# Starts a headless sway, runs Studio's real GTK host in it, drives a wlr virtual
# pointer (wl button + motion events through the compositor input path) and asserts
# the window geometry that sway reports:
#   1. drag the title region  -> xdg_toplevel.move   -> window position changes
#   2. drag the SE corner     -> xdg_toplevel.resize -> window size changes
# Needs: sway (+ no swaybg needed) at $SWAY_DIR, python with pywayland at $PV_PY,
#        lyn built (target/debug/lyn, target/lyn_gui_cli). Never touches your session.
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SWAY_DIR="${SWAY_DIR:-$HOME/.local/zap-engines/sway/usr/bin}"
PV_VENV="${PV_VENV:-$HOME/.local/zap-engines/pv}"
PV_PY="${PV_PY:-$PV_VENV/bin/python}"
if ! "$PV_PY" -c 'import pywayland' 2>/dev/null; then
  python3 -m venv "$PV_VENV" && "$PV_VENV/bin/pip" -q install pywayland || { echo "need pywayland (pip install pywayland)"; exit 2; }
  PV_PY="$PV_VENV/bin/python"
fi
LYN_ROOT="${LYN_ROOT:-$HOME/Proyectos/lyn}"
T="$(mktemp -d /tmp/zap_window_e2e.XXXXXX)"
export XDG_RUNTIME_DIR="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"
fail=0; pids=()
cleanup() { for p in "${pids[@]}"; do kill "$p" 2>/dev/null; done; pkill -P $$ 2>/dev/null; rm -rf "$T"; }
trap cleanup EXIT
ok()  { echo "ok   $1"; }
bad() { echo "FAIL $1"; fail=1; }

unset SWAYSOCK WAYLAND_DISPLAY
printf 'input * events disabled\noutput HEADLESS-1 resolution 1400x900\n' > "$T/sway.conf"
WLR_BACKENDS=headless WLR_LIBINPUT_NO_DEVICES=1 WLR_RENDERER=pixman "$SWAY_DIR/sway" -c "$T/sway.conf" > "$T/sway.out" 2>&1 &
SWAYPID=$!; pids+=("$SWAYPID")
sleep 4
SOCK="$(ls -t "$XDG_RUNTIME_DIR"/sway-ipc.*."$SWAYPID".sock 2>/dev/null | head -1)"
DISP="$(ls -t "$XDG_RUNTIME_DIR"/wayland-* 2>/dev/null | grep -v lock | head -1 | xargs -r basename)"
[[ -S "$SOCK" ]] || { echo "no sway socket"; cat "$T/sway.out"; exit 2; }
export SWAYSOCK="$SOCK" WAYLAND_DISPLAY="$DISP"
SM() { "$SWAY_DIR/swaymsg" "$@"; }

mkfifo "$T/ptr.fifo"
"$PV_PY" "$ROOT/scripts/window_rig/vptr.py" "$T/ptr.fifo" > "$T/ptr.out" 2>&1 &
pids+=("$!"); sleep 3
kill -0 "$!" 2>/dev/null || { echo "virtual pointer failed:"; cat "$T/ptr.out"; exit 2; }
send() { timeout 5 bash -c 'echo "$@" > "$0"' "$T/ptr.fifo" "$@"; sleep 0.25; }

(
  cd "$ROOT"
  unset DBUS_SESSION_BUS_ADDRESS
  export GDK_DEBUG=no-portals GTK_USE_PORTAL=0 GDK_BACKEND=wayland GSK_RENDERER=cairo \
    PATH="$LYN_ROOT/target/debug:$PATH" LYN_ROOT LYN_GUI_DIR="$T/gui" LAT_PORT=17592 LAT_HOME="$T/lat" \
    ZAP_STUDIO_CONNS="$T/conns" ZAP_STUDIO_ACTIVE="$T/active" ZAP_STUDIO_CACHE="$T/cache" \
    ZAP_STUDIO_BRIDGE="$T/br.sock" ZAP_STUDIO_AUDIT="$T/audit" ZAP_STUDIO_TX="$T/tx" \
    ZAP_STUDIO_HIST="$T/hist" ZAP_STUDIO_JOB="$T/job" ZAP_STUDIO_SYSF="$T/sysf" ZAP_STUDIO_TYPEF="$T/typef"
  exec "${LYN_BIN:-lyn}" --eval studio/start.lyn > "$T/studio.out" 2>&1
) &
pids+=("$!")

rect() { SM -t get_tree | python3 -c "
import json,sys
def w(n):
    if n.get('pid') and n.get('name'): print(n['rect']['x'],n['rect']['y'],n['rect']['width'],n['rect']['height']); return True
    return any(w(c) for c in n.get('nodes',[])+n.get('floating_nodes',[]))
w(json.load(sys.stdin))"; }
for _ in $(seq 1 60); do [[ -n "$(rect)" ]] && break; sleep 1; done
sleep 4
[[ -n "$(rect)" ]] || { echo "studio window never appeared"; tail -5 "$T/studio.out"; exit 2; }
SM floating enable > /dev/null; SM "move position 20 20" > /dev/null; sleep 2

read -r X Y W H <<< "$(rect)"
# --- move: press on the title drag region (empty gap in the header), drag by (-10,+40) ---
gx=$((X + 785)); gy=$((Y + 18))
send move $((gx - 5)) "$gy"; send move "$gx" "$gy"; send down
for d in 5 10 20 30 40; do send move $((gx + d)) $((gy + d)); done
send up; sleep 1.5
read -r X2 Y2 W2 H2 <<< "$(rect)"
if [[ "$((X2 - X))" == 40 && "$((Y2 - Y))" == 40 && "$W2" == "$W" ]]; then ok "move: ($X,$Y) -> ($X2,$Y2)"; else bad "move: ($X,$Y,$W) -> ($X2,$Y2,$W2)"; fi
# --- resize: grab the SE corner, drag outward by (+60,+42) ---
cx=$((X2 + W2 - 3)); cy=$((Y2 + H2 - 3))
send move $((cx - 6)) $((cy - 6)); send move "$cx" "$cy"; send down
for d in 10 20 40 60; do send move $((cx + d)) $((cy + d * 7 / 10)); done
send up; sleep 2
read -r X3 Y3 W3 H3 <<< "$(rect)"
dw=$((W3 - W2)); dh=$((H3 - H2))
if (( dw >= 55 && dw <= 65 && dh >= 38 && dh <= 46 && X3 == X2 && Y3 == Y2 )); then ok "resize SE: ${W2}x${H2} -> ${W3}x${H3}"; else bad "resize SE: ${W2}x${H2} -> ${W3}x${H3}"; fi
(( fail == 0 )) && echo "OK zap_window_e2e" || { echo "FAILED zap_window_e2e"; exit 1; }
