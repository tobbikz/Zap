#!/usr/bin/env bash
# Headless Zap Studio smoke: studio.lyn drives the headless gui host with sim input against a real latticed.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
T="${TMPDIR:-/tmp}"
export LAT_HOME="$T/zap_studio_smoke_$$" LAT_PORT="${LAT_PORT:-17541}"
export LYN_GUI_DIR="$T/zap_studio_gui_smoke_$$" ZAP_STUDIO_SMOKE="$T/zap_studio_smoke"
rm -rf "$LAT_HOME" "$ZAP_STUDIO_SMOKE"_*.png
mkdir -p "$LAT_HOME"
OUT="$(bash "$ROOT/scripts/zap_studio.sh" --headless)"
echo "$OUT"
rm -rf "$LAT_HOME" "$LYN_GUI_DIR"
grep -q 'SMOKE conn=1' <<<"$OUT"
grep -q 'SMOKE dbs=1' <<<"$OUT"
grep -q 'SMOKE sel=0' <<<"$OUT"
grep -Eq 'SMOKE res_bytes=[1-9]' <<<"$OUT"
grep -q 'SMOKE status=query ok' <<<"$OUT"
test -s "${ZAP_STUDIO_SMOKE}_studio.png"
echo "OK zap_studio_smoke (screen: ${ZAP_STUDIO_SMOKE}_studio.png)"
