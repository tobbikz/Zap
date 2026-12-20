#!/bin/sh
# OS helper for studio/lattice.lyn (the app logic lives in .lyn).
# `sh_eval` rejects shell metacharacters on purpose, so quoting / pipes / jq live here and
# Lyn only passes plain file paths:
#   lattice.sh ping | status | databases
#   lattice.sh sql FILE        run FILE (SQL text; `--` comment lines dropped) as zap.sql
#   lattice.sh pretty FILE     pretty-print the JSON line in FILE (raw text when it is not JSON)
set -u
HOST="${LAT_HOST:-127.0.0.1}"
PORT="${LAT_PORT:-17540}"
CLIENT="${LAT_INTENT_CLIENT:-$HOME/Projects/Lyn-DB/tools/intent_tcp_client.py}"
[ -f "$CLIENT" ] || CLIENT="$HOME/Proyectos/Lyn-DB/tools/intent_tcp_client.py"

intent() { python3 "$CLIENT" --host "$HOST" --port "$PORT" "$@" 2>&1; }

sql() { intent --kind zap.sql --sql "$(grep -v '^[[:space:]]*--' "$1")"; }

case "${1:-}" in
  ping) intent --kind chat.ping ;;
  status) intent --kind zap.status ;;
  sql) sql "$2" ;;
  pretty) jq . "$2" 2>/dev/null || cat "$2" ;;
  databases)
    t="${TMPDIR:-/tmp}/zap_studio_dbq.sql"
    printf 'SHOW DATABASES;\n' >"$t"
    sql "$t" | jq -r '.result.databases[]?' 2>/dev/null
    ;;
  *) echo "usage: lattice.sh ping|status|databases|sql FILE|pretty FILE" >&2; exit 2 ;;
esac
