#!/usr/bin/env bash
# Zap → Lattice INTENT smoke (no TUI)
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
BRIDGE="${LAT_BRIDGE:-/home/iks/Projects/Lyn-DB/tools/zap_bridge.py}"
H="${TMPDIR:-/tmp}/zap_lattice_$$"
rm -rf "$H"
export LAT_HOME="$H"

python3 "$BRIDGE" sql 'CREATE TABLE users (id i64, amt i64)' >/dev/null
python3 "$BRIDGE" sql 'INSERT INTO users (id, amt) VALUES (1, 100)' >/dev/null
out="$(python3 "$BRIDGE" sql 'SELECT amt FROM users WHERE id = 1')"
echo "$out" | grep -q 'amt'
echo "$out" | grep -q '100'
python3 "$BRIDGE" sql 'SHOW METRICS' | grep -q 'ok'
python3 /home/iks/Projects/Lyn-DB/tools/intent.py --one '{"kind":"chat.ping"}' | grep -q '"pong": true'

rm -rf "$H"
echo "OK zap→lattice INTENT"
