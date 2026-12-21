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
PERSONA="${ZAP_STUDIO_PERSONA:-$CFG/persona.toml}"
RECENTT="${ZAP_STUDIO_RECENTT:-$CFG/recent_tables}"
THEMES="${ZAP_STUDIO_THEMES:-$CFG/themes}"
ACTIVE="${ZAP_STUDIO_ACTIVE:-$CFG/active}"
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
  bm_set)
    # bm_set N SQLFILE: replace bookmark N with the text of the file (rename = edit the stored SQL)
    [ -f "$BOOKMARKS" ] || { echo "bookmark not found"; exit 0; }
    line=$(grep -v '^[[:space:]]*--' "$3" | tr '\n\t' '  ' | sed 's/  */ /g; s/^ //; s/ $//')
    [ -n "$line" ] || { echo "bookmark text empty"; exit 0; }
    n=$(wc -l < "$BOOKMARKS" | tr -d ' ')
    [ "$2" -lt "$n" ] 2>/dev/null || { echo "bookmark not found"; exit 0; }
    if awk -v i="$(( $2 + 1 ))" -v t="$line" 'NR != i && $0 == t { f = 1 } END { exit !f }' "$BOOKMARKS"; then echo "already bookmarked"; exit 0; fi
    awk -v i="$(( $2 + 1 ))" -v t="$line" 'NR == i { print t; next } { print }' "$BOOKMARKS" > "$BOOKMARKS.new" && mv "$BOOKMARKS.new" "$BOOKMARKS"; echo "bookmark renamed" ;;
  rt_add)
    # rt_add PATH: remember a table (per active connection, newest first, 20 kept)
    c=$(head -1 "$ACTIVE" 2>/dev/null); p=$(head -1 "$2"); [ -n "$p" ] || exit 0
    mkdir -p "$(dirname "$RECENTT")"
    { printf '%s|%s\n' "$c" "$p"; [ -f "$RECENTT" ] && grep -vxF "$c|$p" "$RECENTT"; } | head -20 > "$RECENTT.new" && mv "$RECENTT.new" "$RECENTT" ;;
  rt_list) c=$(head -1 "$ACTIVE" 2>/dev/null); [ -f "$RECENTT" ] && awk -F'|' -v c="$c" '$1 == c { print $2 }' "$RECENTT" | head -8 ;;
  persona_get)
    # persona.toml (flat key = value): defaults are written on first use, like the Rust Zap
    python3 - "$PERSONA" <<'PY'
import os, sys, tomllib
p = sys.argv[1]
d = {"superset_url": "", "metabase_url": "", "airflow_url": "", "model_registry_url": "", "bi_export_dir": "", "health_webhook_url": "", "mask_pii": False, "confirm_destructive_ddl": True, "onboarding_tips": True}
if os.path.exists(p):
    try:
        d.update({k: v for k, v in tomllib.load(open(p, "rb")).items() if k in d})
    except Exception as e:
        print("persona_error=%s" % e)
else:
    os.makedirs(os.path.dirname(p), exist_ok=True)
    with open(p, "w") as f:
        for k, v in d.items():
            f.write("%s = %s\n" % (k, ("true" if v else "false") if isinstance(v, bool) else '"%s"' % v))
for k, v in d.items():
    print("%s=%s" % (k, ("1" if v else "0") if isinstance(v, bool) else v))
PY
    ;;
  persona_url)
    # persona_url bi SCHEMA TABLE | airflow | registry -> URL, or `ERR:` text
    kv() { sh "$0" persona_get | awk -F= -v k="$1" '$1 == k { sub(/^[^=]*=/, ""); print }'; }
    case "$2" in
      bi) u=$(kv superset_url); m=$(kv metabase_url)
          if [ -n "$u" ]; then echo "${u%/}/explore/?datasource_type=table&schema=$3&table=$4"
          elif [ -n "$m" ]; then echo "${m%/}/question#?schema=$3&table=$4"
          else echo "ERR:set superset_url or metabase_url in $PERSONA"; fi ;;
      airflow) u=$(kv airflow_url); [ -n "$u" ] && echo "${u%/}/dags" || echo "ERR:set airflow_url in $PERSONA" ;;
      registry) u=$(kv model_registry_url); [ -n "$u" ] && echo "${u%/}" || echo "ERR:set model_registry_url in $PERSONA" ;;
    esac ;;
  open_url)
    u=$(head -1 "$2"); [ -n "$u" ] || exit 0
    if [ -n "${ZAP_STUDIO_OPEN:-}" ]; then "$ZAP_STUDIO_OPEN" "$u" >/dev/null 2>&1 & echo "opened $u"; exit 0; fi
    for b in firefox xdg-open gio sensible-browser; do
      command -v "$b" >/dev/null 2>&1 || continue
      if [ "$b" = gio ]; then setsid gio open "$u" >/dev/null 2>&1 & else setsid "$b" "$u" >/dev/null 2>&1 & fi
      echo "opened $u"; exit 0
    done
    echo "no browser opener (tried firefox, xdg-open, gio, sensible-browser): $u" ;;
  webhook_post)
    u=$(sh "$0" persona_get | awk -F= '$1 == "health_webhook_url" { sub(/^[^=]*=/, ""); print }')
    [ -n "$u" ] || { echo "health_webhook_url empty in $PERSONA"; exit 0; }
    curl -sS -m 15 -X POST -H 'Content-Type: text/plain' --data-binary 'zap health check fail test' "$u" >/dev/null 2>&1 && echo "webhook POST ok" || echo "webhook POST failed: $u" ;;
  sync_push|sync_pull)
    # queries dir lives in a git repo: push = add + commit + push, pull = ff-only pull
    mkdir -p "$QUERIES"; top=$(git -C "$QUERIES" rev-parse --show-toplevel 2>/dev/null) || { echo "queries dir is not inside a git repository: cd $QUERIES && git init && git remote add origin URL"; exit 0; }
    if [ "$1" = sync_pull ]; then o=$(git -C "$top" pull --ff-only 2>&1); echo "${o:-pulled (ff-only)}"; exit 0; fi
    git -C "$top" add -A -- "$QUERIES" >/dev/null 2>&1
    if [ -n "$(git -C "$top" status --porcelain -- "$QUERIES")" ]; then git -C "$top" commit -q -m "queries: sync $(date '+%Y-%m-%d %H:%M')" 2>&1 | tail -2; fi
    o=$(git -C "$top" push 2>&1); echo "${o:-pushed queries}" ;;
  brain_ask)
    q=$(head -c 2000 "$2"); [ -n "$q" ] || { echo "empty question"; exit 0; }
    for b in "${BRAIN_CLI:-}" brain rag; do
      [ -n "$b" ] || continue; command -v "$b" >/dev/null 2>&1 || continue
      o=$("$b" ask "$q" 2>&1) && [ -n "$o" ] && { printf '%s\n' "$o"; exit 0; }
    done
    if [ -n "${BRAIN_MCP:-}" ]; then
      # Brain as an MCP server over stdio (BRAIN_MCP = the server command; BRAIN_VAULT etc. are inherited): initialize + tools/call brain_ask
      o=$(BRAIN_Q="$q" python3 - <<'PYEOF' 2>&1
import json, os, shlex, subprocess, sys
p = subprocess.Popen(shlex.split(os.environ["BRAIN_MCP"]), stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True)
def send(m): p.stdin.write(json.dumps(m) + "\n"); p.stdin.flush()
def recv(i):
    while True:
        ln = p.stdout.readline()
        if not ln: raise SystemExit("brain MCP server closed the pipe")
        m = json.loads(ln)
        if m.get("id") == i: return m
try:
    send({"jsonrpc": "2.0", "id": 1, "method": "initialize", "params": {"protocolVersion": "2024-11-05", "capabilities": {}, "clientInfo": {"name": "zap-studio", "version": "1"}}})
    recv(1); send({"jsonrpc": "2.0", "method": "notifications/initialized"})
    send({"jsonrpc": "2.0", "id": 2, "method": "tools/call", "params": {"name": "brain_ask", "arguments": {"query": os.environ["BRAIN_Q"]}}})
    r = recv(2)
    if "error" in r or r.get("result", {}).get("isError"): raise SystemExit("brain_ask failed: " + json.dumps(r.get("error") or r["result"])[:300])
    out = []
    for c in r["result"].get("content", []):
        t = c.get("text", "")
        try:
            j = json.loads(t)
            hits = j.get("hits", []) if isinstance(j, dict) else []
            for h in hits:
                out.append("[%s · %s]\n%s\n\n---\n" % (h.get("path", ""), h.get("score", ""), h.get("text") or h.get("chunk_text") or h.get("snippet") or json.dumps(h)))
            if not hits: out.append("(no hits from Brain MCP)")
        except ValueError:
            out.append(t)
    print("\n".join(out))
finally:
    p.kill()
PYEOF
      ) && { printf '%s\n' "$o"; exit 0; }
    fi
    command -v psql >/dev/null 2>&1 || { echo "brain/rag CLI not on PATH (set BRAIN_CLI or use BRAIN_DSN SQL); psql not found either"; exit 0; }
    PGOPTIONS='-c client_min_messages=warning' psql "${BRAIN_DSN:-postgresql://127.0.0.1:5432/brain}" -v ON_ERROR_STOP=1 -At -F ' · ' -v q="$q" <<'SQL' 2>&1 | head -200
SELECT '[' || path || ' · ' || round(score::numeric, 3) || E']\n' || chunk_text || E'\n\n---\n' FROM brain.consult(:'q'::text, 12) ORDER BY score DESC NULLS LAST;
SQL
    ;;
  theme_list) [ -d "$THEMES" ] && (cd "$THEMES" && ls *.toml 2>/dev/null | sed 's/\.toml$//') ;;
  theme_pairs)
    # theme_pairs NAME -> `from to` colour pairs for gui.palette: the Studio dark palette mapped to the user theme (extends = "light" starts from the light pairs)
    f="$THEMES/$2.toml"; [ -f "$f" ] || { echo "no such theme: $2"; exit 0; }
    python3 - "$f" <<'PY'
import sys, tomllib, re
d = tomllib.load(open(sys.argv[1], "rb"))
c = d.get("colors", {})
slots = {"bg": "#0a1426", "surface": "#0f1d35", "surface_2": "#0c182e", "border": "#1a2c4b", "text": "#e8eefb", "muted": "#8ea3c4", "faint": "#566c8f",
         "accent": "#2f6bff", "accent_hover": "#5a8fff", "accent_press": "#1f55e0", "hover": "#14284a", "press": "#1b3562", "selection": "#15356b", "zebra": "#0c1930",
         "success": "#3ec28f", "success_hover": "#5ad8a6", "danger": "#f0646c", "warn": "#e5b254", "info": "#6cb4ff",
         "syn_keyword": "#7aa7ff", "syn_function": "#7cc4ff", "syn_string": "#7fd6a0", "syn_number": "#f2a66b", "syn_comment": "#5a7094", "syn_ident": "#cfd9ee"}
alias = {"fg": "text", "fg_muted": "muted", "fg_dim": "faint", "border_idle": "border", "border_focus": "accent", "warning": "warn", "error": "danger", "syn_identifier": "syn_ident", "surface_3": "hover", "modal": "surface", "accent_warm": "warn"}
out = {}
for k, v in c.items():
    k = alias.get(k, k)
    if k in slots and re.fullmatch(r"#[0-9a-fA-F]{6}", str(v)):
        out[k] = str(v)
# derived hover/press follow the accent / success when not given explicitly
if "accent" in out:
    out.setdefault("accent_hover", out["accent"]); out.setdefault("accent_press", out["accent"])
if "success" in out:
    out.setdefault("success_hover", out["success"])
for k, v in out.items():
    print("%s %s" % (slots[k], v))
if d.get("extends") == "light":
    print("#extends light")
PY
    ;;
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
    sh "$0" bm_list | awk -F'|' '{ print "Bookmark: " $2 "|click:bm." $1 "|" }'
    sh "$0" bm_list | awk -F'|' '{ print "Bookmark edit: " $2 "|click:bmren." $1 "|" }'
    sh "$0" bm_list | awk -F'|' '{ print "Bookmark delete: " $2 "|click:bmdel." $1 "|" }'
    sh "$0" rt_list | awk '{ print "Recent table: " $0 "|click:rt." $0 "|" }'
    sh "$0" theme_list | awk '{ print "Theme: " $0 "|click:theme." $0 "|" }'
    sh "$(dirname "$0")/lattice.sh" conn_list 2>/dev/null | awk -F'|' 'NF >= 1 && $1 != "" { p = ($10 == "1") ? 1 : 0; print p "|" $1 "|" $2 }' | sort -t'|' -k1,1nr | awk -F'|' '{ print "Connect: " (($1 == 1) ? "* " : "") $2 " (" $3 ")|click:cnuse." $2 "|" ($1 == 1 ? "pinned" : "") }' ;;
  keymap) [ -f "$KEYMAP" ] && grep -v '^[[:space:]]*#' "$KEYMAP" | grep '=' ;;
  *) echo "usage: tools.sh git_*|search|files_list|recent_*|plugin_*|agent_*|sess_*|term_here|cmd_run|bm_*|keymap" >&2; exit 2 ;;
esac
exit 0
