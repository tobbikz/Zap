#!/usr/bin/env bash
# Headless Zap Studio smoke (lyn-gui dump + latticed INTENT)
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
export ZAP_STUDIO_DUMP=1
export LAT_HOME="${TMPDIR:-/tmp}/zap_studio_smoke_$$"
export LYN_GUI_SOCK="${TMPDIR:-/tmp}/zap_studio_smoke_gui_$$.sock"
export LAT_PORT="${LAT_PORT:-17541}"
rm -rf "$LAT_HOME"
mkdir -p "$LAT_HOME"
bash "$ROOT/scripts/zap_studio.sh"
rm -rf "$LAT_HOME"
echo "OK zap_studio_smoke"
