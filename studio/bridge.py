#!/usr/bin/env python3
"""Zap Studio bridge: long-lived processes behind one unix socket.

Lyn (the Studio) is a synchronous, one-shot-shell program. LSP servers, debug adapters, a terminal and Neovim are
long-lived, so the bridge owns them and exposes a tiny line protocol. Transport only: all product logic stays in .lyn.

  bridge.py serve            run the daemon (foreground)
  bridge.py call CMD [ARG..] one request; ARG "@file" is replaced by the file's text; prints the reply text

Commands
  ping | list | stop ID
  lsp_start ID CMD..         spawn a language server (stdio) and run initialize
  lsp_open ID FILE           textDocument/didOpen
  lsp_diag ID FILE           diagnostics as  line:col|severity|message
  lsp_hover ID FILE L C      hover text (0-based L C)
  lsp_complete ID FILE L C   completion labels, one per line
  lsp_def ID FILE L C        definition locations  file:line:col
  rpc ID METHOD JSON         raw LSP request, raw JSON reply
  dap_start ID CMD..         spawn a debug adapter (stdio)
  dap_req ID COMMAND [JSON]  DAP request, raw JSON response body
  dap_events ID              drain queued DAP events (one JSON per line)
  term_start ID [CMD..]      pty terminal (default $SHELL) with a 30x110 screen emulation
  term_send ID TEXT          type a line into the terminal (Enter is added; \\e = Escape, \\t = Tab)
  term_screen ID             current screen text
  nvim_start ID [FILE]       headless Neovim with a listen socket
  nvim_expr ID EXPR          evaluate a Vim expression
  nvim_keys ID KEYS          feed keys (<Esc>, <CR>, ... as in :help key-notation)
  nvim_buf ID                current buffer text
  tunnel_open ID [OPTS..] USER@HOST L:RH:RP   ssh -L tunnel kept alive (stop ID closes it); ZAP_STUDIO_SSH overrides ssh
  sql_open ID [K=V..] CMD..  persistent SQL CLI session (sqlite3 / psql / mysql), for manual transactions
  sql_run ID TEXT            run text in it, reply = the CLI output
  sql_close ID
"""
import fcntl
import json
import os
import re
import select
import signal
import socket
import subprocess
import sys
import termios
import threading
import time

SOCK = os.environ.get("ZAP_STUDIO_BRIDGE") or "/tmp/zap_studio_bridge_%d.sock" % os.getuid()
SESS = {}
LOCK = threading.RLock()


# ---- Content-Length framed JSON-RPC (LSP and DAP) --------------------------------------------------------------------
class Framed:
    def __init__(self, cmd, dap=False):
        self.dap = dap
        self.p = subprocess.Popen(cmd, stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL,
                                  start_new_session=True)
        self.seq = 0
        self.wait = {}          # id/seq -> [Event, message]
        self.events = []        # DAP events / LSP notifications
        self.diag = {}          # uri -> list (LSP)
        self.cv = threading.Condition()
        self.alive = True
        threading.Thread(target=self._read, daemon=True).start()

    def _read(self):
        f = self.p.stdout
        while True:
            n = None
            while True:
                ln = f.readline()
                if not ln:
                    self.alive = False
                    with self.cv:
                        self.cv.notify_all()
                    return
                ln = ln.strip()
                if not ln:
                    break
                if ln.lower().startswith(b"content-length:"):
                    n = int(ln.split(b":")[1])
            if n is None:
                continue
            body = f.read(n)
            try:
                m = json.loads(body)
            except Exception:
                continue
            self._dispatch(m)

    def _dispatch(self, m):
        with self.cv:
            if self.dap:
                if m.get("type") == "response":
                    self.wait[m.get("request_seq")] = m
                elif m.get("type") == "event":
                    self.events.append(m)
                elif m.get("type") == "request":     # reverse requests (runInTerminal): decline politely
                    self.send({"type": "response", "request_seq": m["seq"], "success": False,
                               "command": m.get("command"), "message": "unsupported"})
            else:
                if "id" in m and ("result" in m or "error" in m) and "method" not in m:
                    self.wait[m["id"]] = m
                elif m.get("method") == "textDocument/publishDiagnostics":
                    p = m["params"]
                    self.diag[p["uri"]] = p.get("diagnostics", [])
                elif "method" in m and "id" in m:   # server->client request: answer null so the server keeps going
                    self.send({"jsonrpc": "2.0", "id": m["id"], "result": None})
                else:
                    self.events.append(m)
            self.cv.notify_all()

    def send(self, obj):
        b = json.dumps(obj).encode()
        self.p.stdin.write(b"Content-Length: %d\r\n\r\n" % len(b) + b)
        self.p.stdin.flush()

    def request(self, a, b=None, timeout=15):
        with self.cv:
            self.seq += 1
            sid = self.seq
        if self.dap:
            self.send({"seq": sid, "type": "request", "command": a, "arguments": b or {}})
        else:
            self.send({"jsonrpc": "2.0", "id": sid, "method": a, "params": b or {}})
        end = time.time() + timeout
        with self.cv:
            while sid not in self.wait:
                left = end - time.time()
                if left <= 0 or not self.alive:
                    return {"error": "timeout" if self.alive else "process exited"}
                self.cv.wait(left)
            return self.wait.pop(sid)

    def notify(self, method, params):
        self.send({"jsonrpc": "2.0", "method": method, "params": params})

    def close(self):
        try:
            self.p.kill()
        except Exception:
            pass


# ---- terminal with a small screen emulation ---------------------------------------------------------------------------
class Screen:
    def __init__(self, rows=30, cols=110):
        self.rows, self.cols = rows, cols
        self.g = [[" "] * cols for _ in range(rows)]
        self.r = self.c = 0
        self.st = 0
        self.buf = ""

    def _scroll(self):
        self.g.pop(0)
        self.g.append([" "] * self.cols)

    def _nl(self):
        if self.r == self.rows - 1:
            self._scroll()
        else:
            self.r += 1

    def feed(self, s):
        for ch in s:
            if self.st == 0:
                if ch == "\x1b":
                    self.st = 1
                elif ch == "\n":
                    self._nl()
                elif ch == "\r":
                    self.c = 0
                elif ch == "\b":
                    self.c = max(0, self.c - 1)
                elif ch == "\t":
                    self.c = min(self.cols - 1, (self.c // 8 + 1) * 8)
                elif ch == "\x07" or ord(ch) < 32:
                    pass
                else:
                    if self.c >= self.cols:
                        self.c = 0
                        self._nl()
                    self.g[self.r][self.c] = ch
                    self.c += 1
            elif self.st == 1:
                if ch == "[":
                    self.st, self.buf = 2, ""
                elif ch in "]P_^X":
                    self.st = 3
                else:
                    self.st = 0
            elif self.st == 2:
                if ch.isalpha() or ch in "@`~":
                    self._csi(self.buf, ch)
                    self.st = 0
                else:
                    self.buf += ch
            elif self.st == 3:       # OSC / DCS / APC: ends with BEL or ESC \
                if ch == "\x07":
                    self.st = 0
                elif ch == "\x1b":
                    self.st = 4
            elif self.st == 4:
                self.st = 0 if ch == "\\" else 3

    def _csi(self, p, f):
        p = p.lstrip("?>")
        a = [int(x) if x.isdigit() else 0 for x in p.split(";")] if p else []
        n = a[0] if a and a[0] else 1
        if f == "A":
            self.r = max(0, self.r - n)
        elif f == "B":
            self.r = min(self.rows - 1, self.r + n)
        elif f == "C":
            self.c = min(self.cols - 1, self.c + n)
        elif f == "D":
            self.c = max(0, self.c - n)
        elif f == "G":
            self.c = min(self.cols - 1, max(0, n - 1))
        elif f in "Hf":
            self.r = min(self.rows - 1, max(0, (a[0] if a and a[0] else 1) - 1))
            self.c = min(self.cols - 1, max(0, (a[1] if len(a) > 1 and a[1] else 1) - 1))
        elif f == "J":
            m = a[0] if a else 0
            if m == 2 or m == 3:
                self.g = [[" "] * self.cols for _ in range(self.rows)]
            elif m == 0:
                for x in range(self.c, self.cols):
                    self.g[self.r][x] = " "
                for y in range(self.r + 1, self.rows):
                    self.g[y] = [" "] * self.cols
            elif m == 1:
                for y in range(0, self.r):
                    self.g[y] = [" "] * self.cols
                for x in range(0, self.c + 1):
                    self.g[self.r][x] = " "
        elif f == "K":
            m = a[0] if a else 0
            rng = range(self.c, self.cols) if m == 0 else range(0, self.c + 1) if m == 1 else range(self.cols)
            for x in rng:
                self.g[self.r][x] = " "
        elif f == "P":
            row = self.g[self.r]
            del row[self.c:self.c + n]
            row.extend([" "] * (self.cols - len(row)))

    def text(self):
        rows = ["".join(r).rstrip() for r in self.g]
        while rows and not rows[-1]:
            rows.pop()
        return "\n".join(rows)


class Term:
    def __init__(self, cmd):
        self.scr = Screen()
        m, s = os.openpty()
        fcntl.ioctl(s, termios.TIOCSWINSZ, struct_pack(30, 110))
        env = dict(os.environ, TERM="xterm", COLUMNS="110", LINES="30")
        self.p = subprocess.Popen(cmd, stdin=s, stdout=s, stderr=s, start_new_session=True, close_fds=True, env=env,
                                  preexec_fn=lambda: fcntl.ioctl(0, termios.TIOCSCTTY, 0))
        os.close(s)
        self.m = m
        self.last = 0.0
        threading.Thread(target=self._pump, daemon=True).start()

    def _pump(self):
        dec = __import__("codecs").getincrementaldecoder("utf-8")("replace")
        while True:
            try:
                r, _, _ = select.select([self.m], [], [], 0.5)
                if r:
                    d = os.read(self.m, 4096)
                    if not d:
                        return
                    with LOCK:
                        self.scr.feed(dec.decode(d))
                        self.last = time.time()
            except OSError:
                return

    def send(self, text):
        os.write(self.m, text.encode())

    def settle(self, first=3.0, quiet=0.4):
        """wait for output to start (up to `first` s since the call) and then go quiet for `quiet` s"""
        t0 = time.time()
        while time.time() - t0 < first + 5:
            time.sleep(0.05)
            if self.last > t0 and time.time() - self.last > quiet:
                return
            if self.last <= t0 and time.time() - t0 > first:
                return

    def close(self):
        try:
            os.killpg(self.p.pid, signal.SIGKILL)
        except Exception:
            pass


def struct_pack(rows, cols):
    import struct
    return struct.pack("HHHH", rows, cols, 0, 0)


# ---- persistent SQL CLI session (manual transactions) ------------------------------------------------------------------
class Sql:
    MARK = "__ZAP_END__"

    def __init__(self, argv, env=None):
        self.argv = argv
        base = os.path.basename(argv[0])
        self.mark_cmd = {"sqlite3": ".print %s", "duckdb": ".print %s", "psql": "\\echo %s", "mysql": "SELECT '%s';"}.get(base, ".print %s") % self.MARK
        self.p = subprocess.Popen(argv, stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                                  start_new_session=True, env=dict(os.environ, **(env or {})))
        self.lock = threading.Lock()
        self.marker_rows = 2 if base == "mysql" else 1  # mysql prints the marker twice: column header, then the value

    @staticmethod
    def terminated(text):
        """psql / mysql / sqlite3 keep reading until `;`: a statement typed without it would swallow the end marker."""
        for ln in reversed(text.rstrip().split("\n")):
            t = ln.strip()
            if not t or t.startswith("--") or t.startswith("#"):
                continue
            return t.endswith(";") or t.startswith("\\") or t.startswith(".") or t.lower().endswith("\\g")
        return True

    def run(self, text, timeout=60):
        with self.lock:
            text = text.rstrip("\n")
            if not self.terminated(text):
                text += "\n;"
            self.p.stdin.write((text + "\n" + self.mark_cmd + "\n").encode())
            self.p.stdin.flush()
            out, end, seen = [], time.time() + timeout, 0
            fd = self.p.stdout.fileno()
            buf = b""
            while time.time() < end:
                r, _, _ = select.select([fd], [], [], 0.2)
                if r:
                    d = os.read(fd, 65536)
                    if not d:
                        return "error: session ended"
                    buf += d
                    lines = buf.split(b"\n")
                    buf = lines.pop()
                    for ln in lines:
                        if ln.decode(errors="replace").strip() == self.MARK:
                            seen += 1
                            if seen >= self.marker_rows:
                                return "\n".join(out)
                            continue
                        out.append(ln.decode(errors="replace"))
                elif self.p.poll() is not None:
                    return "error: session ended"
            return "error: timeout"

    def close(self):
        try:
            self.p.kill()
        except Exception:
            pass


# ---- SSH tunnel -------------------------------------------------------------------------------------------------------
class Tunnel:
    def __init__(self, tokens):
        import shlex
        self.tokens = tokens
        spec, target, opts = tokens[-1], tokens[-2], tokens[:-2]
        parts = spec.split(":")
        self.port = int(parts[-3]) if len(parts) >= 3 else int(parts[0])
        cmd = [os.environ.get("ZAP_STUDIO_SSH", "ssh"), "-N", "-o", "ExitOnForwardFailure=yes", "-o", "BatchMode=yes"] + opts + ["-L", spec, target]
        self.p = subprocess.Popen(cmd, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.PIPE, start_new_session=True)

    def wait(self, timeout=15):
        end = time.time() + timeout
        while time.time() < end:
            if self.p.poll() is not None:
                return "error: ssh exited: " + (self.p.stderr.read() or b"").decode(errors="replace").strip()
            try:
                socket.create_connection(("127.0.0.1", self.port), 0.3).close()
                return "tunnel up on 127.0.0.1:%d (use host 127.0.0.1, port %d in the connection)" % (self.port, self.port)
            except OSError:
                time.sleep(0.2)
        return "error: timed out waiting for 127.0.0.1:%d" % self.port

    def close(self):
        try:
            self.p.kill()
        except Exception:
            pass


# ---- neovim --------------------------------------------------------------------------------------------------------------
class Nvim:
    def __init__(self, sid, path):
        self.sock = "/tmp/zap_studio_nvim_%d_%s.sock" % (os.getuid(), re.sub(r"\W", "_", sid))
        if os.path.exists(self.sock):
            os.unlink(self.sock)
        cmd = ["nvim", "--headless", "--clean", "--listen", self.sock]
        if path:
            cmd.append(path)
        self.p = subprocess.Popen(cmd, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
                                  start_new_session=True)
        for _ in range(100):
            if os.path.exists(self.sock):
                break
            time.sleep(0.05)

    def expr(self, e):
        r = subprocess.run(["nvim", "--server", self.sock, "--remote-expr", e], capture_output=True, text=True, timeout=10)
        return (r.stdout or r.stderr).rstrip("\n")

    def keys(self, k):
        r = subprocess.run(["nvim", "--server", self.sock, "--remote-send", k], capture_output=True, text=True, timeout=10)
        return r.stderr.strip() or "ok"

    def close(self):
        try:
            self.p.kill()
        except Exception:
            pass


# ---- command handlers ----------------------------------------------------------------------------------------------------
def uri(path):
    return "file://" + os.path.abspath(path)


LANG = {".c": "c", ".h": "c", ".cc": "cpp", ".cpp": "cpp", ".hpp": "cpp", ".py": "python", ".rs": "rust",
        ".go": "go", ".lua": "lua", ".js": "javascript", ".ts": "typescript", ".sql": "sql", ".lyn": "lyn"}


def get(sid, kind):
    s = SESS.get(sid)
    if not s or not isinstance(s, kind):
        raise ValueError("no %s session %r (start it first)" % (kind.__name__, sid))
    return s


def sev(n):
    return {1: "error", 2: "warning", 3: "info", 4: "hint"}.get(n, "info")


def handle(cmd, a):
    if cmd in ("lsp_start", "dap_start", "term_start") and len(a) == 2 and " " in a[1].strip():
        import shlex
        a = [a[0]] + shlex.split(a[1])      # "lsp_start lsp @file" carries a whole command line in one argument
    if cmd == "ping":
        return "pong"
    if cmd == "list":
        return "\n".join("%s|%s" % (k, type(v).__name__) for k, v in sorted(SESS.items()))
    if cmd == "stop":
        s = SESS.pop(a[0], None)
        if s:
            s.close()
        return "stopped" if s else "no such session"
    if cmd == "tunnel_open":
        import shlex
        toks = shlex.split(a[1]) if len(a) == 2 else a[1:]
        if len(toks) < 2:
            return "error: usage: [ssh options] user@host LOCALPORT:REMOTEHOST:REMOTEPORT"
        if a[0] in SESS:
            SESS.pop(a[0]).close()
        t = Tunnel(toks)
        r = t.wait()
        if r.startswith("error"):
            t.close()
            return r
        SESS[a[0]] = t
        return r
    if cmd == "sql_open":
        if a[0] in SESS:
            SESS.pop(a[0]).close()
        envs = {}
        rest = list(a[1:])
        while rest and "=" in rest[0] and not rest[0].startswith("-") and "/" not in rest[0].split("=")[0]:
            k, v = rest.pop(0).split("=", 1)
            envs[k] = v
        SESS[a[0]] = Sql(rest, envs)
        return "opened"
    if cmd == "sql_run":
        return get(a[0], Sql).run(a[1] if len(a) > 1 else "")
    if cmd == "sql_close":
        s = SESS.pop(a[0], None)
        if s:
            s.close()
        return "closed"
    if cmd == "lsp_start":
        sid, argv = a[0], a[1:]
        if sid in SESS:
            return "already running"
        f = Framed(argv)
        root = os.environ.get("ZAP_STUDIO_ROOT") or os.getcwd()
        r = f.request("initialize", {"processId": os.getpid(), "rootUri": uri(root), "capabilities": {
            "textDocument": {"publishDiagnostics": {}, "hover": {"contentFormat": ["plaintext"]},
                             "completion": {"completionItem": {"snippetSupport": False}}}}}, timeout=30)
        if "error" in r:
            f.close()
            return "error: initialize failed: %s" % r["error"]
        f.notify("initialized", {})
        SESS[sid] = f
        name = r.get("result", {}).get("serverInfo", {}).get("name", argv[0])
        return "started %s" % name
    if cmd == "lsp_open":
        f = get(a[0], Framed)
        txt = open(a[1], errors="replace").read()
        f.diag.pop(uri(a[1]), None)
        f.notify("textDocument/didOpen", {"textDocument": {"uri": uri(a[1]), "languageId": LANG.get(os.path.splitext(a[1])[1], "plaintext"),
                                                           "version": 1, "text": txt}})
        return "opened"
    if cmd == "lsp_diag":
        f = get(a[0], Framed)
        u = uri(a[1])
        end = time.time() + 8
        with f.cv:
            while u not in f.diag and time.time() < end and f.alive:
                f.cv.wait(0.2)
            ds = f.diag.get(u)
        if ds is None:
            return "no diagnostics received (open the file first)"
        return "\n".join("%d:%d|%s|%s" % (d["range"]["start"]["line"] + 1, d["range"]["start"]["character"] + 1,
                                          sev(d.get("severity")), d.get("message", "").replace("\n", " ")) for d in ds) or "clean"
    if cmd in ("lsp_hover", "lsp_complete", "lsp_def"):
        f = get(a[0], Framed)
        pos = {"textDocument": {"uri": uri(a[1])}, "position": {"line": int(a[2]), "character": int(a[3])}}
        m = {"lsp_hover": "textDocument/hover", "lsp_complete": "textDocument/completion", "lsp_def": "textDocument/definition"}[cmd]
        r = f.request(m, pos)
        if "error" in r:
            return "error: %s" % json.dumps(r["error"])
        res = r.get("result")
        if cmd == "lsp_hover":
            c = (res or {}).get("contents")
            if isinstance(c, dict):
                c = c.get("value", "")
            elif isinstance(c, list):
                c = "\n".join(x.get("value", x) if isinstance(x, dict) else x for x in c)
            return c or "no hover"
        if cmd == "lsp_complete":
            items = res.get("items", []) if isinstance(res, dict) else (res or [])
            return "\n".join(i["label"].strip() for i in items[:60]) or "no completions"
        locs = res if isinstance(res, list) else ([res] if res else [])
        return "\n".join("%s:%d:%d" % ((l.get("uri") or l.get("targetUri")).replace("file://", ""),
                                       (l.get("range") or l.get("targetSelectionRange"))["start"]["line"] + 1,
                                       (l.get("range") or l.get("targetSelectionRange"))["start"]["character"] + 1) for l in locs) or "no definition"
    if cmd == "rpc":
        return json.dumps(get(a[0], Framed).request(a[1], json.loads(a[2]) if len(a) > 2 and a[2] else {}))
    if cmd == "dap_start":
        if a[0] in SESS:
            return "already running"
        SESS[a[0]] = Framed(a[1:], dap=True)
        return "started"
    if cmd == "dap_req":
        late = a[1] in ("launch", "attach")      # adapters answer these only after configurationDone
        r = get(a[0], Framed).request(a[1], json.loads(a[2]) if len(a) > 2 and a[2] else {}, timeout=1.5 if late else 15)
        if late and r.get("error") == "timeout":
            return "sent (the adapter answers after configurationDone)"
        return json.dumps(r.get("body", r)) if r.get("success", True) else "error: %s" % r.get("message", r)
    if cmd == "dap_events":
        f = get(a[0], Framed)
        with f.cv:
            ev, f.events = f.events, []
        return "\n".join(json.dumps(e) for e in ev)
    if cmd == "term_start":
        if a[0] in SESS:
            return "already running"
        SESS[a[0]] = Term(a[1:] or [os.environ.get("ZAP_STUDIO_SHELL") or os.environ.get("SHELL", "/bin/sh")])
        SESS[a[0]].settle()
        return "started"
    if cmd == "term_send":
        t = get(a[0], Term)
        t.send(" ".join(a[1:]).replace("\\n", "\r").replace("\\t", "\t").replace("\\e", "\x1b") + "\r")
        t.settle()
        return "sent"
    if cmd == "term_screen":
        with LOCK:
            return get(a[0], Term).scr.text()
    if cmd == "nvim_start":
        if a[0] in SESS:
            return "already running"
        SESS[a[0]] = Nvim(a[0], a[1] if len(a) > 1 else "")
        return "started"
    if cmd == "nvim_expr":
        return get(a[0], Nvim).expr(" ".join(a[1:]))
    if cmd == "nvim_keys":
        return get(a[0], Nvim).keys(" ".join(a[1:]))
    if cmd == "nvim_buf":
        return get(a[0], Nvim).expr("join(getline(1,'$'), \"\\n\")")
    return "error: unknown command %r" % cmd


def serve():
    if os.path.exists(SOCK):
        try:
            c = socket.socket(socket.AF_UNIX)
            c.connect(SOCK)
            c.close()
            print("bridge already running")
            return
        except OSError:
            os.unlink(SOCK)
    s = socket.socket(socket.AF_UNIX)
    s.bind(SOCK)
    os.chmod(SOCK, 0o600)
    s.listen(8)
    signal.signal(signal.SIGTERM, lambda *_: (cleanup(), sys.exit(0)))

    def one(c):
        try:
            data = b""
            while not data.endswith(b"\n"):
                d = c.recv(65536)
                if not d:
                    break
                data += d
            req = json.loads(data)
            if req["cmd"] == "shutdown":
                c.sendall(json.dumps({"out": "bye"}).encode() + b"\n")
                cleanup()
                os._exit(0)
            try:
                out = handle(req["cmd"], req.get("args", []))
            except Exception as e:  # report, never die
                out = "error: %s" % e
            c.sendall(json.dumps({"out": out}).encode() + b"\n")
        except Exception:
            pass
        finally:
            c.close()

    while True:
        c, _ = s.accept()
        threading.Thread(target=one, args=(c,), daemon=True).start()


def cleanup():
    for v in list(SESS.values()):
        v.close()
    try:
        os.unlink(SOCK)
    except OSError:
        pass


def call(cmd, args):
    args = [open(x[1:], errors="replace").read().rstrip("\n") if x.startswith("@") and len(x) > 1 and os.path.isfile(x[1:]) else x for x in args]
    if not os.path.exists(SOCK):
        subprocess.Popen([sys.executable, os.path.abspath(__file__), "serve"], stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL,
                         stderr=subprocess.DEVNULL, start_new_session=True)
        for _ in range(60):
            if os.path.exists(SOCK):
                break
            time.sleep(0.05)
    c = socket.socket(socket.AF_UNIX)
    c.settimeout(60)
    try:
        c.connect(SOCK)
    except OSError as e:
        print("error: bridge unreachable: %s" % e)
        return
    c.sendall(json.dumps({"cmd": cmd, "args": args}).encode() + b"\n")
    data = b""
    while not data.endswith(b"\n"):
        d = c.recv(65536)
        if not d:
            break
        data += d
    print(json.loads(data)["out"] if data else "error: no reply")


if __name__ == "__main__":
    if len(sys.argv) < 2 or sys.argv[1] in ("-h", "--help"):
        print(__doc__)
    elif sys.argv[1] == "serve":
        serve()
    elif sys.argv[1] == "call":
        call(sys.argv[2], sys.argv[3:])
    else:
        print(__doc__)
