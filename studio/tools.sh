#!/bin/sh
# IDE-side OS helper for Zap Studio (ported from the Rust crates ide-git, ide-search, ide-fs, ide-plugins,
# ide-agents, ide-sessions, ide-term, ide-config). `sh_eval` rejects shell metacharacters, so Lyn only passes
# plain words and file paths; anything free-form (commit message, search pattern, shell command) is a file.
#   tools.sh git_status | git_diff | git_log | git_branches | git_stage_all | git_unstage_all | git_pull | git_push
#   tools.sh git_checkout BRANCH | git_commit MSGFILE | git_blame FILE
#   tools.sh search PATTERNFILE            project-wide text search (rg, else grep)
#   tools.sh files_list                    *.sql files under the root, one per line
#   tools.sh recent_add FILE_WITH_PATH | recent_list
#   tools.sh plugin_list | plugin_run ID FILE LINE   (TOML manifests in ZAP_STUDIO_PLUGINS)
#   tools.sh agent_list | agent_launch ID            (agents.toml; opens the agent CLI in a terminal window)
#   tools.sh sess_list | sess_launch ID              (sessions.toml: ssh / rdp profiles)
#   tools.sh term_here                     open a terminal in the project root
#   tools.sh cmd_run CMDFILE               run the shell command in CMDFILE (30 s limit), print its output
#   tools.sh bm_add SQLFILE | bm_list | bm_get N | bm_del N      bookmarks
#   tools.sh keymap                        user key bindings (ZAP_STUDIO_KEYMAP)
# Env: ZAP_STUDIO_ROOT (default $PWD) ZAP_STUDIO_TERM (terminal command; default: first of kitty alacritty foot wezterm
# gnome-terminal konsole xterm) ZAP_STUDIO_PLUGINS ZAP_STUDIO_AGENTS ZAP_STUDIO_SESSIONS ZAP_STUDIO_RECENT ZAP_STUDIO_BOOKMARKS
set -u
ROOT="${ZAP_STUDIO_ROOT:-$PWD}"
QUERIES="${ZAP_STUDIO_QUERIES:-$HOME/.config/zap-studio/queries}"
MIGS="${ZAP_STUDIO_MIGRATIONS:-$ROOT/migrations}"
CFG="${XDG_CONFIG_HOME:-$HOME/.config}/zap-studio"
PLUGINS="${ZAP_STUDIO_PLUGINS:-$CFG/plugins}"
AGENTS="${ZAP_STUDIO_AGENTS:-$CFG/agents.toml}"
SESSIONS="${ZAP_STUDIO_SESSIONS:-$CFG/sessions.toml}"
RECENT="${ZAP_STUDIO_RECENT:-$CFG/recent}"
BOOKMARKS="${ZAP_STUDIO_BOOKMARKS:-$CFG/bookmarks}"
KEYMAP="${ZAP_STUDIO_KEYMAP:-$CFG/keymap}"
g() { git -C "$ROOT" "$@" 2>&1; }

# open `sh SCRIPTFILE` in a terminal window (the tools below are interactive: ssh, agent CLIs, a shell)
term_open() {
  s="$1"
  if [ -n "${ZAP_STUDIO_TERM:-}" ]; then $ZAP_STUDIO_TERM "$s" >/dev/null 2>&1 & echo "launched"; return 0; fi
  for t in kitty alacritty foot wezterm gnome-terminal konsole xterm; do
    command -v "$t" >/dev/null 2>&1 || continue
    case "$t" in
      gnome-terminal) gnome-terminal -- sh "$s" >/dev/null 2>&1 & ;;
      wezterm) wezterm start -- sh "$s" >/dev/null 2>&1 & ;;
      *) "$t" -e sh "$s" >/dev/null 2>&1 & ;;
    esac
    echo "launched in $t"; return 0
  done
  echo "no terminal emulator found (set ZAP_STUDIO_TERM)"; return 1
}
tmp_script() { f=$(mktemp "${TMPDIR:-/tmp}/zap_studio_term.XXXXXX") && printf '%s\n' "$1" > "$f" && echo "$f"; }

# TOML -> lines through python tomllib; $1 = file, $2 = python expression body printing lines from `d`
toml_lines() {
  [ -f "$1" ] || return 0
  python3 -c '
import sys, tomllib
d = tomllib.load(open(sys.argv[1], "rb"))
'"$2" "$1" 2>/dev/null
}

case "${1:-}" in
  git_status) g status -sb ;;
  git_diff) g diff --stat; echo; g diff | head -400 ;;
  git_log) g log --oneline --decorate -40 ;;
  git_branches) g branch --format='%(refname:short)' ;;
  git_checkout) g checkout "$2" ;;
  git_stage_all) g add -A && echo "staged all changes" ;;
  git_unstage_all) g reset -q && echo "unstaged all changes" ;;
  git_commit) g commit -q -F "$2" && g log --oneline -1 ;;
  git_blame) g blame --date=short -- "$2" | head -300 ;;
  git_pull) g pull --ff-only ;;
  git_push) g push ;;

  search)
    pat=$(head -1 "$2")
    [ -n "$pat" ] || { echo "empty pattern"; exit 0; }
    if command -v rg >/dev/null 2>&1; then
      rg -n --no-heading -S -m 20 -g '!.git' -e "$pat" "$ROOT" 2>&1 | sed "s|^$ROOT/||" | head -300
    else
      grep -rnI --exclude-dir=.git -e "$pat" "$ROOT" 2>&1 | sed "s|^$ROOT/||" | head -300
    fi ;;
  files_list)
    if command -v rg >/dev/null 2>&1; then rg --files -g '*.sql' "$ROOT" 2>/dev/null; else find "$ROOT" -name '*.sql' -not -path '*/.git/*' 2>/dev/null; fi | sed "s|^$ROOT/||" | grep -v ' ' | sort | head -60 ;;
  recent_add)
    p=$(head -1 "$2"); [ -n "$p" ] || exit 0
    mkdir -p "$(dirname "$RECENT")"
    { printf '%s\n' "$p"; [ -f "$RECENT" ] && grep -vxF -- "$p" "$RECENT"; } | head -20 > "$RECENT.new" && mv "$RECENT.new" "$RECENT" ;;
  recent_list) [ -f "$RECENT" ] && grep -v ' ' "$RECENT" | head -8 ;;

  plugin_list)
    mkdir -p "$PLUGINS"
    if [ ! -f "$PLUGINS/example-echo.toml" ]; then
      printf 'name = "example"\ndescription = "Sample local plugin"\n\n[[commands]]\nid = "example.echo"\ntitle = "Echo current file path"\nrun = "echo file={file} root={root} line={line}"\n' > "$PLUGINS/example-echo.toml"
    fi
    for f in "$PLUGINS"/*.toml; do
      toml_lines "$f" 'for c in d.get("commands", []): print(c["id"] + "|" + c["title"])'
    done ;;
  plugin_run)
    cmd=""
    for f in "$PLUGINS"/*.toml; do
      c=$(python3 -c '
import sys, tomllib
d = tomllib.load(open(sys.argv[1], "rb"))
for c in d.get("commands", []):
    if c["id"] == sys.argv[2]: print(c["run"])' "$f" "$2" 2>/dev/null)
      [ -n "$c" ] && cmd="$c"
    done
    [ -n "$cmd" ] || { echo "unknown plugin command $2"; exit 0; }
    cmd=$(printf '%s' "$cmd" | sed "s|{file}|$3|g; s|{root}|$ROOT|g; s|{line}|${4:-1}|g")
    timeout 30 sh -c "$cmd" 2>&1 ;;

  agent_list)
    mkdir -p "$(dirname "$AGENTS")"
    if [ ! -f "$AGENTS" ]; then
      printf '[[agent]]\nid = "cursor"\nname = "Cursor agent"\ncommand = "agent"\n\n[[agent]]\nid = "claude"\nname = "Claude Code"\ncommand = "claude"\n\n[[agent]]\nid = "opencode"\nname = "OpenCode"\ncommand = "opencode"\n\n[[agent]]\nid = "python"\nname = "Python REPL"\ncommand = "python3"\n\n[[agent]]\nid = "dbt"\nname = "dbt shell"\ncommand = "bash -lc \\"dbt --help; exec bash\\""\n' > "$AGENTS"
    fi
    toml_lines "$AGENTS" 'for a in d.get("agent", []): print(a["id"] + "|" + a["name"])' ;;
  agent_launch)
    cmd=$(python3 -c '
import sys, tomllib
d = tomllib.load(open(sys.argv[1], "rb"))
for a in d.get("agent", []):
    if a["id"] == sys.argv[2]: print(a["command"])' "$AGENTS" "$2" 2>/dev/null)
    [ -n "$cmd" ] || { echo "unknown agent $2"; exit 0; }
    s=$(tmp_script "cd '$ROOT' && $cmd; printf 'Press Enter to close'; read x")
    term_open "$s" ;;

  sess_list)
    toml_lines "$SESSIONS" 'for s in d.get("session", []): print(s["id"] + "|" + s.get("kind", "ssh") + "|" + s["name"])' ;;
  sess_launch)
    cmd=$(python3 -c '
import os, sys, tomllib
d = tomllib.load(open(sys.argv[1], "rb"))
for s in d.get("session", []):
    if s["id"] != sys.argv[2]: continue
    host, user = s.get("host", ""), s.get("user", "")
    dest = (user + "@" + host) if user else host
    if s.get("kind", "ssh") == "ssh":
        a = ["ssh", "-o", "StrictHostKeyChecking=accept-new"]
        if s.get("port", 22) not in (0, 22): a += ["-p", str(s["port"])]
        if s.get("identity_file"): a += ["-i", os.path.expanduser(s["identity_file"])]
        if s.get("jump_host"): a += ["-J", s["jump_host"]]
        print(" ".join(a + [dest]))
    else:
        pref = s.get("rdp_client", "")
        for c in ([pref] if pref else []) + ["xfreerdp", "wlfreerdp", "remmina"]:
            if any(os.access(os.path.join(p, c), os.X_OK) for p in os.environ["PATH"].split(":")):
                if c == "remmina": print("remmina -c rdp://" + dest)
                else:
                    g = ("/g:" + s["gateway"]) if s.get("gateway") else ""
                    print("%s /v:%s%s %s" % (c, host, (":" + str(s["port"])) if s.get("port") else "", ("/u:" + user) if user else "") + " " + g)
                break
        else: print("echo no RDP client found")' "$SESSIONS" "$2" 2>/dev/null)
    [ -n "$cmd" ] || { echo "unknown session $2"; exit 0; }
    s=$(tmp_script "$cmd; printf 'Press Enter to close'; read x")
    term_open "$s" ;;
  term_here)
    s=$(tmp_script "cd '$ROOT' && exec \${SHELL:-sh}")
    term_open "$s" ;;
  cmd_run) cd "$ROOT" && timeout 30 sh "$2" 2>&1 ;;

  bm_add)
    mkdir -p "$(dirname "$BOOKMARKS")"
    line=$(grep -v '^[[:space:]]*--' "$2" | tr '\n\t' '  ' | sed 's/  */ /g; s/^ //; s/ $//')
    [ -n "$line" ] || exit 0
    { [ -f "$BOOKMARKS" ] && grep -vxF -- "$line" "$BOOKMARKS"; printf '%s\n' "$line"; } > "$BOOKMARKS.new" && mv "$BOOKMARKS.new" "$BOOKMARKS" ;;
  bm_list) [ -f "$BOOKMARKS" ] && cut -c1-60 "$BOOKMARKS" | nl -w1 -s'|' -v0 ;;
  bm_get) [ -f "$BOOKMARKS" ] && sed -n "$(( $2 + 1 ))p" "$BOOKMARKS" ;;
  bm_del) [ -f "$BOOKMARKS" ] && sed -i "$(( $2 + 1 ))d" "$BOOKMARKS" ;;
  query_save)
    # query_save NAMEFILE BODYFILE: store the body as a named query file; folder/name groups queries (one level)
    n=$(head -1 "$2" | tr -c 'A-Za-z0-9_/-' '_' | sed 's#//*#/#g; s#^/##; s#/$##' | head -c 60); [ -n "$n" ] || { echo "name required"; exit 0; }
    case "$n" in */*/*) n=$(printf '%s' "$n" | awk -F/ '{ print $1 "/" $NF }') ;; esac
    mkdir -p "$QUERIES/$(dirname "$n")" && cp "$3" "$QUERIES/$n.sql" && echo "saved $QUERIES/$n.sql" ;;
  query_list) [ -d "$QUERIES" ] && (cd "$QUERIES" && find . -name '*.sql' | sed 's#^\./##; s#\.sql$##' | sort | head -60) ;;
  query_get) case "$2" in *..*) ;; *) cat "$QUERIES/$2.sql" 2>/dev/null ;; esac ;;
  typef_set) d="${ZAP_STUDIO_TYPEF:-$HOME/.config/zap-studio/typefilter}"; mkdir -p "$(dirname "$d")"; head -1 "$2" > "$d"; echo "explorer filter: $(cat "$d")" ;;
  mig_save)
    n=$(tr -c 'A-Za-z0-9_-' '_' < "$2" | head -c 60); [ -n "$n" ] || { echo "name required"; exit 0; }
    mkdir -p "$MIGS"; f="$MIGS/$(date +%Y%m%d%H%M%S)_$n.sql"
    cp "$3" "$f" && printf '%s|saved|%s\n' "$f" "$(date +%FT%T)" >> "$MIGS/.journal" && echo "$f" ;;
  mig_latest) ls "$MIGS"/*.sql 2>/dev/null | tail -1 ;;
  mig_mark) printf '%s|applied|%s\n' "$2" "$(date +%FT%T)" >> "$MIGS/.journal" && echo "marked applied: $2" ;;
  mig_status)
    ls "$MIGS"/*.sql >/dev/null 2>&1 || { echo "no migrations in $MIGS"; exit 0; }
    for f in "$MIGS"/*.sql; do
      st=pending; grep -q "^$f|applied|" "$MIGS/.journal" 2>/dev/null && st=applied
      printf '%s  %s\n' "$st" "$(basename "$f")"
    done ;;
  pack_export)
    # connections without passwords (field 7), path read from the file $2
    dest=$(head -1 "$2"); CONNS="${ZAP_STUDIO_CONNS:-$HOME/.config/zap-studio/connections}"
    [ -f "$CONNS" ] || { echo "no saved connections"; exit 0; }
    awk -F'|' -v OFS='|' '{ $7 = ""; print }' "$CONNS" > "$dest" && echo "exported $(wc -l < "$dest" | tr -d ' ') connections (no passwords) to $dest" ;;
  pack_import)
    src=$(head -1 "$2"); CONNS="${ZAP_STUDIO_CONNS:-$HOME/.config/zap-studio/connections}"
    [ -f "$src" ] || { echo "no such file: $src"; exit 0; }
    mkdir -p "$(dirname "$CONNS")"; umask 077; touch "$CONNS"; added=0
    while IFS= read -r ln; do
      nm=${ln%%|*}; [ -n "$nm" ] || continue
      grep -q "^$nm|" "$CONNS" || { printf '%s\n' "$ln" >> "$CONNS"; added=$((added+1)); }
    done < "$src"
    chmod 600 "$CONNS"; echo "imported $added new connections" ;;
  mkdirp) d=$(head -1 "$2"); mkdir -p "$d" && echo "$d" ;;
  root) echo "$ROOT" ;;
  session_dir) d="${ZAP_STUDIO_SESS:-${XDG_DATA_HOME:-$HOME/.local/share}/zap-studio/session}"; mkdir -p "$d" && echo "$d" ;;
  palette_extra)
    # dynamic palette entries (label|event|hint) for git branches, files, recent files, plugins, agents, sessions, bookmarks
    git -C "$ROOT" rev-parse --git-dir >/dev/null 2>&1 && g branch --format='%(refname:short)' | head -12 | awk '{ print "Git checkout: " $0 "|click:gitco." $0 "|" }'
    [ -f "$RECENT" ] && grep -v ' ' "$RECENT" | head -6 | awk '{ print "Recent: " $0 "|click:file." $0 "|" }'
    sh "$0" files_list | head -30 | awk '{ print "File: " $0 "|click:file." $0 "|" }'
    sh "$0" plugin_list | awk -F'|' '{ print "Plugin: " $2 "|click:plug." $1 "|" }'
    sh "$0" agent_list | awk -F'|' '{ print "Agent: " $2 "|click:agent." $1 "|" }'
    sh "$0" sess_list | awk -F'|' '{ print "Session (" $2 "): " $3 "|click:sess." $1 "|" }'
    sh "$0" query_list | awk '{ print "Query: " $0 "|click:q." $0 "|" }'
    sh "$0" bm_list | awk -F'|' '{ print "Bookmark: " $2 "|click:bm." $1 "|" }' ;;
  keymap) [ -f "$KEYMAP" ] && grep -v '^[[:space:]]*#' "$KEYMAP" | grep '=' ;;
  *) echo "usage: tools.sh git_*|search|files_list|recent_*|plugin_*|agent_*|sess_*|term_here|cmd_run|bm_*|keymap" >&2; exit 2 ;;
esac
exit 0
