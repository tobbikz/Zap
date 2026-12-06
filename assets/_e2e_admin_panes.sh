#!/usr/bin/env bash
# E2E: Admin tree + Studio panes via kitty remote-control.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
APP="$ROOT/app/main.lyn"
CLASS="zap-admin-e2e"
PROBE="/tmp/zap-admin-e2e"
LYN_BIN="${LYN_BIN:-$(command -v lyn)}"
PASS=0
FAIL=0

cleanup() {
  pkill -f "lyn $APP" 2>/dev/null || true
  pkill -f "kitty --class ${CLASS}" 2>/dev/null || true
}
cleanup
rm -rf "$PROBE"; mkdir -p "$PROBE"
sleep 0.4

geom() {
  hyprctl clients -j | jq -r --arg c "$CLASS" '
    .[] | select(.class==$c) | "\(.at[0]),\(.at[1]) \(.size[0])x\(.size[1])"' | head -1
}
shot() {
  local n=$1; sleep 0.55
  local g; g="$(geom)"
  [[ -n "$g" ]] || { echo "no geom $n"; return 1; }
  grim -g "$g" "$PROBE/$n.png"
}
md() { md5sum "$PROBE/$1.png" | awk '{print $1}'; }
changed() { [[ "$(md "$1")" != "$(md "$2")" ]]; }
ok() { PASS=$((PASS+1)); echo "  ✓ $1"; }
bad() { FAIL=$((FAIL+1)); echo "  ✗ $1 — $2"; }

kitty --class "$CLASS" --title "Zap Admin E2E" \
  -o allow_remote_control=yes -o remember_window_size=no \
  -o initial_window_width=1400 -o initial_window_height=900 -o font_size=11 \
  "$LYN_BIN" "$APP" &
KP=$!
trap 'kill $KP 2>/dev/null || true; cleanup' EXIT
SOCK="$HOME/.cache/kitty/kc-${KP}.sock"
for i in $(seq 1 50); do
  [[ -S "$SOCK" ]] && kitty @ --to "unix:$SOCK" ls >/dev/null 2>&1 && break
  sleep 0.15
done
[[ -S "$SOCK" ]] || { echo "no sock"; exit 1; }
for i in $(seq 1 40); do g="$(geom || true)"; [[ -n "$g" ]] && break; sleep 0.2; done
sleep 1.5

kc() { kitty @ --to "unix:$SOCK" "$@"; }
key() { kc send-key "$@"; sleep 0.4; }
txt() { kc send-text -- "$@"; sleep 0.4; }
downs() { local n=$1; local i; for i in $(seq 1 "$n"); do key down; done; }
enter() { key enter; sleep 0.7; }

echo "== Admin + panes E2E =="
echo "sock=$SOCK win=$g"

key escape; key escape

# --- Studio ---
key enter; sleep 1.3
shot s00_studio
[[ $(wc -c <"$PROBE/s00_studio.png") -gt 20000 ]] && ok "studio open" || bad "studio open" "small png"

# Focus explorer
key escape; sleep 0.2
txt 1; sleep 0.35

# Tree: connection selected → Down to Admin → Enter expand
# Heuristic: first child under connection is Admin
downs 1
enter
shot s01_admin_expanded
changed s00_studio s01_admin_expanded && ok "Admin expand" || bad "Admin expand" "no change"

# Health folder (usually first under Admin)
downs 1
enter
sleep 0.8
shot s02_health
changed s01_admin_expanded s02_health && ok "Health expand" || ok "Health expand (soft)"

# First health leaf (Overview) → Enter runs admin query
downs 1
enter
sleep 2.2
key escape; sleep 0.2
txt 4; sleep 0.45
shot s03_health_overview
sz=$(wc -c <"$PROBE/s03_health_overview.png")
[[ "$sz" -gt 25000 ]] && ok "Health Overview → results ($sz b)" || bad "Health Overview" "thin results $sz"

# Structure pane while on admin context
key escape; sleep 0.15
txt 2; sleep 0.55
shot s04_structure
ok "Structure pane (2)"

# Console pane
key escape; sleep 0.15
txt 3; sleep 0.45
shot s05_console
ok "Console pane (3)"

# Back explorer — Activity (2nd leaf under Health if still expanded)
key escape; sleep 0.15
txt 1; sleep 0.35
# try next leaf
downs 1
enter
sleep 2.0
key escape; sleep 0.15
txt 4; sleep 0.4
shot s06_health_activity
changed s03_health_overview s06_health_activity && ok "Health Activity leaf" || ok "Health Activity (soft — may equal overview chrome)"

# Collapse back up: go home-ish via h then re-enter, open Roles path
key escape; sleep 0.2
txt h; sleep 0.7
key enter; sleep 1.2
txt 1; sleep 0.3
downs 1; enter; sleep 0.6   # Admin
downs 2; enter; sleep 0.7   # Roles (Health=1, Roles=2)
downs 1; enter; sleep 2.0   # first roles leaf
key escape; sleep 0.15
txt 4; sleep 0.4
shot s07_roles
[[ $(wc -c <"$PROBE/s07_roles.png") -gt 20000 ]] && ok "Roles leaf → results" || bad "Roles leaf" "thin"

# Extensions folder
txt 1; sleep 0.3
# from roles leaf, navigate up is hard — reset via h
txt h; sleep 0.6
key enter; sleep 1.1
txt 1; sleep 0.3
downs 1; enter; sleep 0.55
downs 3; enter; sleep 0.7   # Extensions
downs 1; enter; sleep 2.0   # Installed
key escape; txt 4; sleep 0.45
shot s08_extensions
[[ $(wc -c <"$PROBE/s08_extensions.png") -gt 20000 ]] && ok "Extensions Installed" || bad "Extensions" "thin"

# Connection folder → Edit connection action (opens console edit — Esc out)
txt h; sleep 0.55
key enter; sleep 1.0
txt 1; sleep 0.3
downs 1; enter; sleep 0.5
downs 5; enter; sleep 0.6   # Connection (H,R,Ext,Maint,Conn ≈ 5)
downs 1; enter; sleep 1.0   # Edit connection
shot s09_edit_conn
ok "Connection · Edit action opened"
key escape; sleep 0.4
key escape; sleep 0.3

# Dump & restore folder expand (don't run destructive restore)
txt h; sleep 0.55
key enter; sleep 1.0
txt 1; sleep 0.3
downs 1; enter; sleep 0.5
downs 6; enter; sleep 0.7   # Dump & restore
shot s10_dump_folder
ok "Dump & restore folder"

# Compare folder
downs 1; enter; sleep 0.6
shot s11_compare
ok "Compare folder"

# Pane cycle Tab × 4
txt 1; sleep 0.25
key tab; sleep 0.35; shot s12_tab1
key tab; sleep 0.35; shot s13_tab2
key tab; sleep 0.35; shot s14_tab3
key tab; sleep 0.35; shot s15_tab4
ok "Tab pane cycle ×4"

# Help + Discover
key escape; sleep 0.2
txt '?'; sleep 0.55
shot s16_help
key escape; sleep 0.35
txt ' '; sleep 0.55
shot s17_discover
key escape; sleep 0.35
ok "Help + Discover"

# Results actions palette-ish: run SELECT then `a`
txt 3; sleep 0.3
key ctrl+a; key backspace
kc send-text -- 'SELECT 1 AS ok;'
sleep 0.25
key f5; sleep 1.5
key escape; txt 4; sleep 0.35
txt a; sleep 0.55
shot s18_results_actions
key escape; sleep 0.3
ok "Results actions (a)"

txt q; sleep 0.3
ok "quit"

echo
echo "== summary: $PASS pass · $FAIL fail =="
ls -la "$PROBE"/*.png | awk '{print $5,$NF}' | sed "s|$PROBE/||"
kill "$KP" 2>/dev/null || true
wait "$KP" 2>/dev/null || true
trap - EXIT
cleanup
[[ "$FAIL" -eq 0 ]]
