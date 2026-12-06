#!/usr/bin/env bash
# Capture Zap Studio screenshots (Hyprland + kitty remote-control + grim).
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="$ROOT/assets"
CLASS="zap-shot"
APP="$ROOT/app/main.lyn"
LYN_BIN="${LYN_BIN:-$(command -v lyn)}"

cleanup() {
  pkill -f "lyn $APP" 2>/dev/null || true
  pkill -f "kitty --class ${CLASS}" 2>/dev/null || true
  sleep 0.2
  # close any leftover zap-shot windows via pid
  hyprctl clients -j | jq -r --arg c "$CLASS" '.[] | select(.class==$c) | .pid' \
    | while read -r p; do kill "$p" 2>/dev/null || true; done
}
cleanup
sleep 0.5

geom() {
  hyprctl clients -j | jq -r --arg c "$CLASS" '
    .[] | select(.class==$c) | "\(.at[0]),\(.at[1]) \(.size[0])x\(.size[1])"' | head -1
}

shot() {
  local name=$1
  sleep 0.65
  local g
  g="$(geom)"
  [[ -n "$g" ]] || { echo "no geom for $name" >&2; return 1; }
  grim -g "$g" "$OUT/$name.png"
  local n
  n=$(magick "$OUT/$name.png" -format '%[fx:int(mean.r*255)],%[fx:int(mean.g*255)],%[fx:int(mean.b*255)]' info: 2>/dev/null || echo "?")
  echo "→ $name.png ($g) $(wc -c <"$OUT/$name.png")b meanRGB=$n"
}

kitty \
  --class "$CLASS" \
  --title "Zap" \
  -o allow_remote_control=yes \
  -o remember_window_size=no \
  -o initial_window_width=1400 \
  -o initial_window_height=900 \
  -o font_size=11 \
  "$LYN_BIN" "$APP" &
KITTY_PID=$!
trap 'kill $KITTY_PID 2>/dev/null || true; cleanup' EXIT

SOCK="$HOME/.cache/kitty/kc-${KITTY_PID}.sock"
for i in $(seq 1 50); do
  [[ -S "$SOCK" ]] && kitty @ --to "unix:$SOCK" ls >/dev/null 2>&1 && break
  sleep 0.15
done
[[ -S "$SOCK" ]] || { echo "kitty socket missing: $SOCK" >&2; exit 1; }
echo "sock=$SOCK pid=$KITTY_PID"

for i in $(seq 1 40); do
  g="$(geom || true)"
  [[ -n "$g" ]] && break
  sleep 0.2
done
echo "win=$g"
sleep 1.6

kc() { kitty @ --to "unix:$SOCK" "$@"; }
key() { kc send-key "$@"; sleep 0.4; }
txt() { kc send-text -- "$@"; sleep 0.4; }

# Dismiss Discover / modals if somehow open
key escape
key escape
sleep 0.3

# --- 01 Home black ---
shot 01-home-black

# Theme gallery on Home via palette item 6 (send-text; send-key letter/digit is flaky)
# 0 black → 1 dark → 2 nord → 3 mocha → 4 tokyo → 5 dracula → 6 white
cycle_theme() { txt P; sleep 0.35; txt 6; sleep 0.7; }

cycle_theme; shot 07-theme-dark
cycle_theme; shot 08-theme-nord
cycle_theme; shot 09-theme-mocha
cycle_theme; shot 10-theme-tokyo
cycle_theme; shot 11-theme-dracula
cycle_theme; shot 12-theme-white
# back toward dark studio look (one more → black, one → dark) — stay on white? reset to dark
cycle_theme  # white → black
cycle_theme  # black → dark
sleep 0.3

# --- Studio ---
key enter
sleep 1.4
shot 02-studio-explorer

# Console: Esc out of any mode, 3 to focus console (enters edit_mode)
key escape
sleep 0.25
txt 3
sleep 0.4
key ctrl+a
sleep 0.15
key backspace
sleep 0.25
kc send-text -- 'SELECT id, email, active FROM users ORDER BY id LIMIT 25;'
sleep 0.45
shot 04-studio-console

# Run with F5 (avoid ctrl+enter releasing bare Enter → cell modal)
key f5
sleep 2.0
# ensure Results focus, dismiss any modal
key escape
sleep 0.2
txt 4
sleep 0.5
shot 03-studio-results

# Structure
key escape
sleep 0.2
txt 2
sleep 0.55
shot 05-studio-structure

# Results fullscreen
key escape
sleep 0.2
txt 4
sleep 0.35
key ctrl+f
sleep 0.8
shot 06-results-fullscreen
key ctrl+f
sleep 0.3

cp -f "$OUT/03-studio-results.png" "$OUT/hero-results-hover.png"
echo "→ hero-results-hover.png (from 03)"

key escape
sleep 0.15
txt q
sleep 0.35
kill "$KITTY_PID" 2>/dev/null || true
wait "$KITTY_PID" 2>/dev/null || true
trap - EXIT
rm -f "$OUT"/_test*.png "$OUT"/_rc_*.png
echo '--- summary ---'
md5sum "$OUT"/0*.png "$OUT"/1*.png "$OUT"/hero-results-hover.png | sed 's|'"$OUT"'/||'
echo done
