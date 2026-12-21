#!/usr/bin/env python3
"""Zap Studio engines that have no usable CLI (or only a clumsy one): ClickHouse over HTTP, Elasticsearch, Trino,
BigQuery (REST), Snowflake (SQL API), Redis (RESP), MongoDB (OP_MSG), SQL Server (via sqlcmd).

  engines.py DRIVER sql FILE        run the query / command in FILE -> JSON array of row objects on stdout (exit 1 + message on stderr)
  engines.py DRIVER dbs | schemas DB | tables DB.SCHEMA | columns DB.SCHEMA.TABLE      -> one entry per line (columns: name|type)
  engines.py DRIVER browse DB.SCHEMA.TABLE                                           -> the query Studio shows on double-click

Connection comes from the environment (lattice.sh passes it, the password never appears in argv):
  ZE_HOST ZE_PORT ZE_DB ZE_USER ZE_PASS ZE_TLS (disable|prefer|require|verify-ca|verify-full) ZE_OAUTH (token store file)
Dots inside object names (indices like logs-2026.12.20, redis keys) are shown as U+2024 so that db.schema.table stays splittable.
"""
import base64, csv, hashlib, hmac, io, json, os, re, shlex, socket, ssl, struct, subprocess, sys, time
import urllib.error, urllib.parse, urllib.request

DOT = "\u2024"
E = os.environ.get
HOST, PORT, DB, USER, PASS, TLS = E("ZE_HOST", ""), E("ZE_PORT", ""), E("ZE_DB", ""), E("ZE_USER", ""), E("ZE_PASS", ""), E("ZE_TLS", "")
CA, CERT, KEY = E("ZE_CA", ""), E("ZE_CERT", ""), E("ZE_KEY", "")  # connection options ca= / cert= / key= (PEM paths)
MAXROWS = 500


def enc(n):
    return str(n).replace(".", DOT)


def dec(n):
    return str(n).replace(DOT, ".")


class Fail(Exception):
    pass


# ---- OAuth token store -------------------------------------------------------------------------------------
def oauth_path():
    return E("ZAP_STUDIO_OAUTH") or os.path.join(E("XDG_CONFIG_HOME") or os.path.expanduser("~/.config"), "zap-studio", "oauth")


def oauth_get(key):
    for k in ([key] if isinstance(key, str) else key):
        if E(k):
            return E(k)
    try:
        for ln in open(oauth_path()):
            a, _, b = ln.rstrip("\n").partition("=")
            if a in ([key] if isinstance(key, str) else key) and b:
                return b
    except OSError:
        pass
    return ""


# ---- HTTP helper ---------------------------------------------------------------------------------------------
def ctx(verify):
    c = ssl.create_default_context(cafile=CA or None)  # ca=PATH adds a trust anchor on top of the system store
    if CERT:
        c.load_cert_chain(CERT, KEY or None)  # client certificate (mutual TLS)
    if not verify:
        c.check_hostname = False
        c.verify_mode = ssl.CERT_NONE
    return c


def base_url(default_port, https_ports=(443, 8443, 9440)):
    h = HOST.strip().rstrip("/") or "127.0.0.1"
    if h.startswith("http://") or h.startswith("https://"):
        return h
    port = int(PORT) if PORT.isdigit() and int(PORT) else default_port
    if TLS == "disable":
        scheme = "http"
    elif TLS in ("require", "verify-ca", "verify-full"):
        scheme = "https"
    else:
        scheme = "https" if port in https_ports else "http"
    return "%s://%s:%d" % (scheme, h, port)


def http(method, url, body=None, headers=None, auth=None, timeout=120):
    h = dict(headers or {})
    if auth and auth[0]:
        h["Authorization"] = "Basic " + base64.b64encode(("%s:%s" % auth).encode()).decode()
    data = body.encode() if isinstance(body, str) else body
    req = urllib.request.Request(url, data=data, method=method, headers=h)
    try:
        r = urllib.request.urlopen(req, timeout=timeout, context=ctx(TLS in ("verify-ca", "verify-full")) if url.startswith("https") else None)
        return r.status, r.read().decode("utf-8", "replace")
    except urllib.error.HTTPError as e:
        return e.code, e.read().decode("utf-8", "replace")
    except urllib.error.URLError as e:
        raise Fail("connection failed: %s" % e.reason)


def jcell(v):
    if v is None or isinstance(v, (int, float, bool)):
        return v
    if isinstance(v, str):
        return v
    if isinstance(v, bytes):
        return "<binary %d bytes>" % len(v)
    return json.dumps(v, ensure_ascii=False, default=lambda o: "<binary %d bytes>" % len(o) if isinstance(o, bytes) else str(o))


def rows_from(cols, data):
    return [{c: jcell(v) for c, v in zip(cols, r)} for r in data[:MAXROWS]]


# ---- ClickHouse HTTP -----------------------------------------------------------------------------------------
class ChHttp:
    def sql(self, q):
        url = base_url(8123, (443, 8443)) + "/?" + urllib.parse.urlencode({"default_format": "JSONEachRow", "output_format_json_quote_64bit_integers": "0", **({"database": DB} if DB else {}), **({"query_id": E("ZE_QUERY_ID")} if E("ZE_QUERY_ID") else {})})
        st, t = http("POST", url, q, {"X-ClickHouse-User": USER or "default", "X-ClickHouse-Key": PASS})
        if st != 200:
            raise Fail("ClickHouse HTTP %d: %s" % (st, t.strip()[:400]))
        return [json.loads(l) for l in t.splitlines() if l.strip()][:MAXROWS * 4]

    def col1(self, q):
        return [str(list(r.values())[0]) for r in self.sql(q)]

    def dbs(self):
        return self.col1("SHOW DATABASES")

    def schemas(self, db):
        return [db]

    def tables(self, p):
        return self.col1("SELECT name FROM system.tables WHERE database='%s' ORDER BY 1" % p.split(".")[-1].replace("'", "''"))

    def columns(self, p):
        d, t = p.split(".")[-2:]
        return ["%s|%s" % (r["name"], r["type"]) for r in self.sql("SELECT name, type FROM system.columns WHERE database='%s' AND table='%s'" % (d, t))]

    def browse(self, p):
        return "SELECT * FROM %s LIMIT 200;" % ".".join(p.split(".")[-2:])


# ---- Elasticsearch -------------------------------------------------------------------------------------------
class Es:
    def req(self, method, path, body=None):
        url = base_url(9200, (443, 9243)) + (path if path.startswith("/") else "/" + path)
        h = {"Content-Type": "application/json"} if body else {}
        if PASS and not USER:  # api key / bearer
            h["Authorization"] = "ApiKey " + PASS
        st, t = http(method, url, body, h, (USER, PASS) if USER else None)
        if st >= 300:
            raise Fail("Elasticsearch HTTP %d: %s" % (st, t.strip()[:240]))
        return t

    @staticmethod
    def split(line):
        m = re.match(r"^(get|post|put|delete|head)\s+(.*)$", line, re.I | re.S)
        if not m:
            return None
        meth, rest = m.group(1).upper(), m.group(2).strip()
        if "\n" in rest:
            path, body = rest.split("\n", 1)
            return meth, path.strip(), body.strip() or None
        i = rest.find("{")
        if i >= 0:
            return meth, (rest[:i].strip() or "/"), rest[i:].strip()
        return meth, rest, None

    def sql(self, line):
        line = dec(line.strip())
        sp = self.split(line)
        if sp:
            meth, path, body = sp
            t = self.req(meth, path, body)
        elif line.startswith("{"):
            t = self.req("POST", "/%s/_search" % dec(DB or "_all"), line)
        else:
            t = self.req("POST", "/%s/_search" % dec(line or DB or "_all"), '{"size":100,"query":{"match_all":{}}}')
        return self.to_rows(t)

    @staticmethod
    def to_rows(t):
        try:
            v = json.loads(t)
        except ValueError:
            return [{"text": t.strip()}] if t.strip() else []
        hits = (v.get("hits") or {}).get("hits") if isinstance(v, dict) else None
        if isinstance(hits, list):
            return [{"_id": h.get("_id"), "_source": json.dumps(h.get("_source"), ensure_ascii=False)} for h in hits[:MAXROWS]]
        if isinstance(v, list) and v and isinstance(v[0], dict):
            cols = list(v[0].keys())
            return [{c: jcell(o.get(c)) for c in cols} for o in v[:MAXROWS] if isinstance(o, dict)]
        return [{"json": json.dumps(v, ensure_ascii=False)}]

    def dbs(self):
        return [DB and dec(DB) or "elasticsearch"]

    def schemas(self, db):
        return ["indices"]

    def tables(self, p):
        v = json.loads(self.req("GET", "/_cat/indices?format=json&h=index"))
        return sorted(enc(x["index"]) for x in v)

    def columns(self, p):
        idx = dec(p.rsplit(".", 1)[-1])
        v = json.loads(self.req("GET", "/%s/_mapping" % idx))
        out = []

        def walk(props, pre):
            for k, d in props.items():
                if "properties" in d:
                    walk(d["properties"], pre + k + ".")
                else:
                    out.append("%s|%s" % (pre + k, d.get("type", "object")))

        for ix in v.values():
            walk((ix.get("mappings") or {}).get("properties", {}), "")
        return out

    def browse(self, p):
        return "GET %s/_search\n{\"size\":100,\"query\":{\"match_all\":{}}}" % dec(p.rsplit(".", 1)[-1])


# ---- Trino -----------------------------------------------------------------------------------------------------
class Trino:
    def sql(self, q, cat=None, sch=None):
        q = q.strip().rstrip(";")
        h = {"X-Trino-User": USER or "zap", "X-Trino-Source": "zap-studio"}
        if cat or DB:
            h["X-Trino-Catalog"] = cat or DB.split(".")[0]
        if sch or ("." in DB):
            h["X-Trino-Schema"] = sch or DB.split(".", 1)[1]
        auth = (USER, PASS) if PASS else None
        base = base_url(8080, (443, 8443))
        st, t = http("POST", base + "/v1/statement", q, h, auth)
        cols, data, deadline = None, [], time.time() + 120
        while True:
            if st != 200:
                raise Fail("Trino HTTP %d: %s" % (st, t.strip()[:300]))
            v = json.loads(t)
            if v.get("error"):
                raise Fail("Trino: %s" % v["error"].get("message", t[:300]))
            if v.get("columns"):
                cols = [c["name"] for c in v["columns"]]
            data += v.get("data") or []
            nu = v.get("nextUri")
            if not nu or len(data) >= MAXROWS:
                if nu and len(data) >= MAXROWS:
                    http("DELETE", nu, None, h, auth)
                break
            if time.time() > deadline:
                raise Fail("Trino query did not finish within 120 s")
            time.sleep(0.05)
            st, t = http("GET", nu, None, h, auth)
        return rows_from(cols or ["status"], data) if cols else [{"status": "OK"}]

    def col1(self, q, **kw):
        return [str(list(r.values())[0]) for r in self.sql(q, **kw)]

    def dbs(self):
        return self.col1("SHOW CATALOGS")

    def schemas(self, db):
        return self.col1("SHOW SCHEMAS FROM %s" % db)

    def tables(self, p):
        return self.col1("SHOW TABLES FROM %s" % p)

    def columns(self, p):
        return ["%s|%s" % (r["Column"], r["Type"]) for r in self.sql("SHOW COLUMNS FROM %s" % p)]

    def browse(self, p):
        return "SELECT * FROM %s LIMIT 200" % p


# ---- BigQuery (REST) -----------------------------------------------------------------------------------------
class Bq:
    def token(self):
        t = oauth_get(["BIGQUERY_ACCESS_TOKEN", "GOOGLE_OAUTH_ACCESS_TOKEN"])
        if t:
            return t
        if PASS:
            return PASS
        try:
            r = subprocess.run(["gcloud", "auth", "print-access-token"], capture_output=True, text=True, timeout=30)
            if r.returncode == 0 and r.stdout.strip():
                return r.stdout.strip()
            raise Fail("no BIGQUERY_ACCESS_TOKEN and gcloud failed: %s" % r.stderr.strip()[:200])
        except FileNotFoundError:
            if HOST and "googleapis.com" not in HOST:
                return "emulator"
            raise Fail("BigQuery needs an access token: palette -> OAuth, or BIGQUERY_ACCESS_TOKEN, or gcloud auth login")

    def base(self):
        h = HOST.strip().rstrip("/")
        if not h:
            return "https://bigquery.googleapis.com"
        if h.startswith("http"):
            return h
        return "http://%s:%s" % (h, PORT or "9050")

    def project(self):
        p = DB or E("BIGQUERY_PROJECT", "")
        if not p:
            raise Fail("BigQuery needs database=project id (or BIGQUERY_PROJECT)")
        return p.split(".")[0]

    def call(self, method, path, body=None):
        st, t = http(method, self.base() + path, json.dumps(body) if body is not None else None,
                     {"Authorization": "Bearer " + self.token(), "Content-Type": "application/json"})
        if st >= 300:
            raise Fail("BigQuery HTTP %d: %s" % (st, t.strip()[:400]))
        v = json.loads(t)
        if v.get("errors"):
            raise Fail("BigQuery errors: " + "; ".join(e.get("message", "") for e in v["errors"]))
        return v

    def sql(self, q):
        p = self.project()
        v = self.call("POST", "/bigquery/v2/projects/%s/queries" % urllib.parse.quote(p), {"query": q, "useLegacySql": False, "maxResults": MAXROWS})
        t0 = time.time()
        while not v.get("jobComplete", True):
            if time.time() - t0 > 60:
                raise Fail("BigQuery job did not complete within 60 s")
            time.sleep(0.5)
            v = self.call("GET", "/bigquery/v2/projects/%s/queries/%s?maxResults=%d" % (urllib.parse.quote(p), urllib.parse.quote(v["jobReference"]["jobId"]), MAXROWS))
        fields = (v.get("schema") or {}).get("fields") or []
        if not fields:
            return [{"status": "OK"}]
        cols = [f["name"] for f in fields]
        rows = [[(c or {}).get("v") for c in r.get("f", [])] for r in v.get("rows", [])]
        # numeric fields come back as strings: type them
        out = []
        for r in rows[:MAXROWS]:
            o = {}
            for f, x in zip(fields, r):
                if x is not None and f.get("type") in ("INTEGER", "INT64"):
                    try: x = int(x)
                    except ValueError: pass
                elif x is not None and f.get("type") in ("FLOAT", "FLOAT64"):
                    try: x = float(x)
                    except ValueError: pass
                elif x is not None and f.get("type") in ("BOOLEAN", "BOOL"):
                    x = (str(x).lower() == "true")
                elif x is not None and f.get("type") == "TIMESTAMP":
                    try: x = time.strftime("%Y-%m-%d %H:%M:%S", time.gmtime(float(x))) + " UTC"
                    except (ValueError, OverflowError): pass
                o[f["name"]] = jcell(x)
            out.append(o)
        return out

    def dbs(self):
        return [self.project()]

    def schemas(self, db):
        v = self.call("GET", "/bigquery/v2/projects/%s/datasets?maxResults=200" % urllib.parse.quote(self.project()))
        return sorted(d["datasetReference"]["datasetId"] for d in v.get("datasets", []))

    def tables(self, p):
        ds = p.split(".")[-1]
        v = self.call("GET", "/bigquery/v2/projects/%s/datasets/%s/tables?maxResults=500" % (urllib.parse.quote(self.project()), urllib.parse.quote(ds)))
        return sorted(t["tableReference"]["tableId"] for t in v.get("tables", []))

    def columns(self, p):
        ds, t = p.split(".")[-2:]
        v = self.call("GET", "/bigquery/v2/projects/%s/datasets/%s/tables/%s" % (urllib.parse.quote(self.project()), urllib.parse.quote(ds), urllib.parse.quote(t)))
        return ["%s|%s" % (f["name"], f["type"]) for f in (v.get("schema") or {}).get("fields", [])]

    def browse(self, p):
        ds, t = p.split(".")[-2:]
        return "SELECT * FROM `%s.%s.%s` LIMIT 200" % (self.project(), ds, t)


# ---- Snowflake (SQL API v2) ----------------------------------------------------------------------------------
class Snow:
    def base(self):
        h = HOST.strip().rstrip("/")
        if h.startswith("http"):
            return h
        if not h:
            raise Fail("Snowflake needs host = account (xy12345.eu-west-1 or xy12345.snowflakecomputing.com)")
        if "." in h and "snowflakecomputing.com" not in h and not PORT:
            h = h + ".snowflakecomputing.com"
        elif "snowflakecomputing.com" not in h and "." not in h:
            h = h + ".snowflakecomputing.com"
        port = int(PORT) if PORT.isdigit() and int(PORT) else 443
        return ("https" if port == 443 else "http") + "://%s:%d" % (h, port)

    def sql(self, q, db=None, schema=None):
        tok = oauth_get(["SNOWFLAKE_TOKEN", "SNOWFLAKE_PASSWORD"]) or PASS
        h = {"Content-Type": "application/json", "Accept": "application/json", "User-Agent": "zap-studio"}
        if tok:
            h["Authorization"] = "Bearer " + tok
            h["X-Snowflake-Authorization-Token-Type"] = "OAUTH"
        body = {"statement": q.strip(), "timeout": 60}
        d = db or (DB.split(".")[0] if DB else "")
        if d:
            body["database"] = d
        if schema or ("." in DB):
            body["schema"] = schema or DB.split(".", 1)[1]
        if E("SNOWFLAKE_WAREHOUSE"):
            body["warehouse"] = E("SNOWFLAKE_WAREHOUSE")
        if E("SNOWFLAKE_ROLE"):
            body["role"] = E("SNOWFLAKE_ROLE")
        st, t = http("POST", self.base() + "/api/v2/statements", json.dumps(body), h)
        deadline = time.time() + 120
        while st == 202:
            v = json.loads(t)
            if time.time() > deadline:
                raise Fail("Snowflake statement did not finish within 120 s")
            time.sleep(0.5)
            st, t = http("GET", self.base() + (v.get("statementStatusUrl") or "/api/v2/statements/" + v["statementHandle"]), None, h)
        try:
            v = json.loads(t)
        except ValueError:
            raise Fail("Snowflake HTTP %d: %s" % (st, t[:300]))
        code, state = str(v.get("code", "")), str(v.get("sqlState", ""))
        if not (state == "00000" or code == "090001" or (st == 200 and "resultSetMetaData" in v)):
            raise Fail("Snowflake: %s" % (v.get("message") or t[:300]))
        meta = (v.get("resultSetMetaData") or {}).get("rowType") or []
        cols = [c["name"] for c in meta]
        data = list(v.get("data") or [])
        parts = (v.get("resultSetMetaData") or {}).get("partitionInfo") or []
        k = 1
        while len(data) < MAXROWS and k < len(parts) and v.get("statementHandle"):
            st2, t2 = http("GET", self.base() + "/api/v2/statements/%s?partition=%d" % (v["statementHandle"], k), None, h)
            if st2 != 200:
                break
            data += json.loads(t2).get("data") or []
            k += 1
        if not cols:
            return [{"status": "OK"}]
        types = [c.get("type", "") for c in meta]
        out = []
        for r in data[:MAXROWS]:
            o = {}
            for c, ty, x in zip(cols, types, r):
                if x is not None and ty in ("fixed", "real"):
                    try: x = int(x) if re.fullmatch(r"-?\d+", str(x)) else float(x)
                    except ValueError: pass
                o[c] = jcell(x)
            out.append(o)
        return out

    def col(self, q, name="name", **kw):
        return [str(r.get(name) or r.get(name.upper()) or list(r.values())[1]) for r in self.sql(q, **kw)]

    def dbs(self):
        return self.col("SHOW DATABASES")

    def schemas(self, db):
        return self.col("SHOW SCHEMAS IN DATABASE %s" % db)

    def tables(self, p):
        d, s = p.split(".")[-2:] if "." in p else (p, "PUBLIC")
        return self.col("SHOW TABLES IN SCHEMA %s.%s" % (d, s))

    def columns(self, p):
        return ["%s|%s" % (r.get("name"), re.sub(r'^\{"type":"(\w+)".*$', r"\1", str(r.get("type")))) for r in self.sql("DESCRIBE TABLE %s" % p)]

    def browse(self, p):
        return "SELECT * FROM %s LIMIT 200" % p


# ---- Redis (RESP) ----------------------------------------------------------------------------------------------
class Redis:
    def connect(self):
        port = int(PORT) if PORT.isdigit() and int(PORT) else 6379
        s = socket.create_connection((HOST or "127.0.0.1", port), timeout=20)
        if TLS in ("require", "verify-ca", "verify-full"):
            s = ctx(TLS != "require").wrap_socket(s, server_hostname=HOST or "127.0.0.1")
        self.f = s.makefile("rwb", buffering=0)
        self.s = s
        if PASS:
            self.cmd(["AUTH"] + ([USER] if USER else []) + [PASS])
        if DB.isdigit() and int(DB):
            self.cmd(["SELECT", DB])

    def cmd(self, args):
        out = b"*%d\r\n" % len(args)
        for a in args:
            a = a.encode() if isinstance(a, str) else a
            out += b"$%d\r\n%s\r\n" % (len(a), a)
        self.f.write(out)
        return self.read()

    def read(self):
        line = self.f.readline()
        if not line:
            raise Fail("redis closed the connection")
        t, rest = line[:1], line[1:].rstrip(b"\r\n")
        if t == b"+":
            return rest.decode()
        if t == b"-":
            raise Fail("redis: " + rest.decode())
        if t == b":":
            return int(rest)
        if t == b"$":
            n = int(rest)
            if n < 0:
                return None
            d = self.f.read(n + 2)[:-2]
            return d.decode("utf-8", "replace")
        if t in (b"*", b"~", b">"):
            n = int(rest)
            return None if n < 0 else [self.read() for _ in range(n)]
        if t == b"%":
            n = int(rest)
            return {self.read(): self.read() for _ in range(n)}
        if t == b"_":
            return None
        if t == b"#":
            return rest == b"t"
        if t == b",":
            return float(rest)
        if t == b"=":
            n = int(rest)
            return self.f.read(n + 2)[:-2].decode("utf-8", "replace")[4:]
        raise Fail("unexpected redis reply %r" % line)

    def sql(self, line):
        line = dec(line.strip())
        if not line:
            raise Fail("empty command")
        if line.upper().startswith("BROWSE "):
            return self.browse_rows(line[7:].strip())
        self.connect()
        args = shlex.split(line)
        r = self.cmd(args)
        return self.rows(args[0].upper(), r)

    def rows(self, c, r):
        if isinstance(r, dict):
            return [{"field": k, "value": jcell(v)} for k, v in r.items()]
        if isinstance(r, list):
            if c == "SCAN" and len(r) == 2 and isinstance(r[1], list):
                return [{"key": k} for k in r[1]]
            if c in ("HGETALL", "CONFIG") and len(r) % 2 == 0 and all(not isinstance(x, list) for x in r):
                return [{"field": r[i], "value": r[i + 1]} for i in range(0, len(r), 2)]
            return [{"idx": i, "value": jcell(v)} for i, v in enumerate(r)][:MAXROWS]
        if c == "INFO" and isinstance(r, str):
            out = []
            for ln in r.splitlines():
                if ":" in ln and not ln.startswith("#"):
                    k, _, v = ln.partition(":")
                    out.append({"key": k, "value": v})
            return out
        return [{"result": r}]

    def browse_rows(self, key):
        self.connect()
        ty = self.cmd(["TYPE", key])
        ttl = self.cmd(["TTL", key])
        head = [{"key": key, "type": ty, "ttl": ttl}]
        if ty == "string":
            return [{"key": key, "type": ty, "ttl": ttl, "value": self.cmd(["GET", key])}]
        if ty == "hash":
            return [{"field": k, "value": v} for k, v in self.pairs(self.cmd(["HGETALL", key]))]
        if ty == "list":
            return [{"idx": i, "value": v} for i, v in enumerate(self.cmd(["LRANGE", key, 0, MAXROWS - 1]))]
        if ty == "set":
            return [{"member": v} for v in self.cmd(["SMEMBERS", key])[:MAXROWS]]
        if ty == "zset":
            z = self.cmd(["ZRANGE", key, 0, MAXROWS - 1, "WITHSCORES"])
            return [{"member": z[i], "score": float(z[i + 1])} for i in range(0, len(z), 2)]
        if ty == "stream":
            return [{"id": e[0], "fields": jcell(self.pairs(e[1]))} for e in self.cmd(["XRANGE", key, "-", "+", "COUNT", MAXROWS])]
        return head

    @staticmethod
    def pairs(r):
        if isinstance(r, dict):
            return list(r.items())
        return [(r[i], r[i + 1]) for i in range(0, len(r), 2)]

    def dbs(self):
        self.connect()
        ks = self.cmd(["INFO", "keyspace"]) or ""
        names = re.findall(r"^(db\d+):", ks, re.M)
        return names or ["db%d" % (int(DB) if DB.isdigit() else 0)]

    def schemas(self, db):
        return ["keys"]

    def tables(self, p):
        d = p.split(".")[0]
        if d.startswith("db") and d[2:].isdigit():
            self.connect()
            self.cmd(["SELECT", d[2:]])
        else:
            self.connect()
        keys, cur = [], "0"
        while len(keys) < 1000:
            r = self.cmd(["SCAN", cur, "COUNT", "500"])
            cur = r[0]
            keys += r[1]
            if cur == "0":
                break
        return sorted(set(enc(k) for k in keys))[:1000]

    def columns(self, p):
        d = p.split(".")[0]
        self.connect()
        if d.startswith("db") and d[2:].isdigit():
            self.cmd(["SELECT", d[2:]])
        k = dec(p.rsplit(".", 1)[-1])
        ty = self.cmd(["TYPE", k])
        return {"string": ["value|string"], "hash": ["field|string", "value|string"], "list": ["idx|int", "value|string"],
                "set": ["member|string"], "zset": ["member|string", "score|float"], "stream": ["id|string", "fields|json"]}.get(ty, ["value|" + ty])

    def browse(self, p):
        return "BROWSE %s" % dec(p.rsplit(".", 1)[-1])


# ---- MongoDB (BSON over OP_MSG) -------------------------------------------------------------------------------
class Bson:
    @staticmethod
    def pack(d):
        body = b"".join(Bson.el(k, v) for k, v in d.items())
        return struct.pack("<i", len(body) + 5) + body + b"\x00"

    @staticmethod
    def el(k, v):
        n = k.encode() + b"\x00"
        if isinstance(v, bool):
            return b"\x08" + n + (b"\x01" if v else b"\x00")
        if isinstance(v, int):
            return (b"\x10" + n + struct.pack("<i", v)) if -2**31 <= v < 2**31 else (b"\x12" + n + struct.pack("<q", v))
        if isinstance(v, float):
            return b"\x01" + n + struct.pack("<d", v)
        if isinstance(v, str):
            b = v.encode()
            return b"\x02" + n + struct.pack("<i", len(b) + 1) + b + b"\x00"
        if v is None:
            return b"\x0a" + n
        if isinstance(v, bytes):
            return b"\x05" + n + struct.pack("<i", len(v)) + b"\x00" + v
        if isinstance(v, dict):
            return b"\x03" + n + Bson.pack(v)
        if isinstance(v, (list, tuple)):
            return b"\x04" + n + Bson.pack({str(i): x for i, x in enumerate(v)})
        raise Fail("cannot encode %r" % (v,))

    @staticmethod
    def unpack(b, i=0):
        ln = struct.unpack_from("<i", b, i)[0]
        end = i + ln
        i += 4
        out = {}
        while i < end - 1:
            t = b[i]
            i += 1
            j = b.index(b"\x00", i)
            k = b[i:j].decode()
            i = j + 1
            v, i = Bson.val(t, b, i)
            out[k] = v
        return out, end

    @staticmethod
    def val(t, b, i):
        if t == 0x01:
            return struct.unpack_from("<d", b, i)[0], i + 8
        if t in (0x02, 0x0d, 0x0e):
            n = struct.unpack_from("<i", b, i)[0]
            return b[i + 4:i + 4 + n - 1].decode("utf-8", "replace"), i + 4 + n
        if t in (0x03, 0x04):
            d, e = Bson.unpack(b, i)
            return (list(d.values()) if t == 0x04 else d), e
        if t == 0x05:
            n = struct.unpack_from("<i", b, i)[0]
            return bytes(b[i + 5:i + 5 + n]), i + 5 + n
        if t == 0x07:
            return b[i:i + 12].hex(), i + 12
        if t == 0x08:
            return b[i] == 1, i + 1
        if t == 0x09:
            ms = struct.unpack_from("<q", b, i)[0]
            return time.strftime("%Y-%m-%dT%H:%M:%S", time.gmtime(ms / 1000)) + ".%03dZ" % (ms % 1000), i + 8
        if t in (0x0a, 0x06, 0xff, 0x7f):
            return None, i
        if t == 0x10:
            return struct.unpack_from("<i", b, i)[0], i + 4
        if t in (0x12, 0x11):
            return struct.unpack_from("<q", b, i)[0], i + 8
        if t == 0x13:
            return "<decimal128>", i + 16
        raise Fail("unsupported BSON type 0x%02x" % t)


class Mongo:
    def __init__(self):
        self.s = None
        self.rid = 1

    def connect(self):
        if self.s:
            return
        port = int(PORT) if PORT.isdigit() and int(PORT) else 27017
        s = socket.create_connection((HOST or "127.0.0.1", port), timeout=30)
        if TLS in ("require", "verify-ca", "verify-full"):
            s = ctx(TLS != "require").wrap_socket(s, server_hostname=HOST or "127.0.0.1")
        self.s = s
        if USER and PASS:
            self.auth()

    def recvn(self, n):
        b = b""
        while len(b) < n:
            c = self.s.recv(n - len(b))
            if not c:
                raise Fail("mongo closed the connection")
            b += c
        return b

    def run(self, db, doc):
        self.connect()
        doc = dict(doc)
        doc["$db"] = db
        body = struct.pack("<I", 0) + b"\x00" + Bson.pack(doc)
        self.s.sendall(struct.pack("<iiii", 16 + len(body), self.rid, 0, 2013) + body)
        self.rid += 1
        h = self.recvn(16)
        ln = struct.unpack("<i", h[:4])[0]
        p = self.recvn(ln - 16)
        d, _ = Bson.unpack(p, 5)
        if d.get("ok") != 1 and d.get("ok") != 1.0:
            raise Fail("mongo: %s" % d.get("errmsg", d))
        return d

    def auth(self):
        # SCRAM-SHA-256 (MongoDB 4.0+), falling back to SCRAM-SHA-1
        adb = E("ZE_AUTHDB") or "admin"
        for mech, algo in (("SCRAM-SHA-256", "sha256"), ("SCRAM-SHA-1", "sha1")):
            try:
                self.scram(adb, mech, algo)
                return
            except Fail as e:
                if "Unsupported mechanism" not in str(e) and "no mechanism" not in str(e).lower() and mech == "SCRAM-SHA-1":
                    raise
                if mech == "SCRAM-SHA-1":
                    raise

    def scram(self, adb, mech, algo):
        nonce = base64.b64encode(os.urandom(18)).decode()
        user = USER.replace("=", "=3D").replace(",", "=2C")
        first_bare = "n=%s,r=%s" % (user, nonce)
        r = self.run(adb, {"saslStart": 1, "mechanism": mech, "payload": ("n,," + first_bare).encode(), "autoAuthorize": 1})
        srv = r["payload"].decode() if isinstance(r["payload"], bytes) else r["payload"]
        parts = dict(x.split("=", 1) for x in srv.split(","))
        pw = PASS
        if algo == "sha1":
            pw = hashlib.md5(("%s:mongo:%s" % (USER, PASS)).encode()).hexdigest()
        salt = base64.b64decode(parts["s"])
        it = int(parts["i"])
        salted = hashlib.pbkdf2_hmac(algo, pw.encode(), salt, it)
        ck = hmac.new(salted, b"Client Key", algo).digest()
        stored = hashlib.new(algo, ck).digest()
        wo_proof = "c=biws,r=%s" % parts["r"]
        auth_msg = "%s,%s,%s" % (first_bare, srv, wo_proof)
        sig = hmac.new(stored, auth_msg.encode(), algo).digest()
        proof = base64.b64encode(bytes(a ^ b for a, b in zip(ck, sig))).decode()
        r2 = self.run(adb, {"saslContinue": 1, "conversationId": r["conversationId"], "payload": ("%s,p=%s" % (wo_proof, proof)).encode()})
        while not r2.get("done"):
            r2 = self.run(adb, {"saslContinue": 1, "conversationId": r["conversationId"], "payload": b""})

    @staticmethod
    def obj_end(s):
        depth, ins, esc = 0, False, False
        for i, c in enumerate(s):
            if ins:
                if esc: esc = False
                elif c == "\\": esc = True
                elif c == '"': ins = False
            elif c == '"': ins = True
            elif c == "{": depth += 1
            elif c == "}":
                depth -= 1
                if depth == 0:
                    return i
        raise Fail("unclosed JSON filter")

    @staticmethod
    def jdoc(s):
        try:
            return json.loads(s)
        except ValueError as e:
            raise Fail("mongo filter JSON: %s" % e)

    def flat(self, docs):
        cols = []
        for d in docs:
            for k in d:
                if k not in cols:
                    cols.append(k)
        return [{c: jcell(d.get(c)) for c in cols} for d in docs]

    def cur(self, db, r):
        docs = list(r["cursor"]["firstBatch"])
        cid = r["cursor"]["id"]
        while cid and len(docs) < MAXROWS:
            r = self.run(db, {"getMore": cid, "collection": r["cursor"]["ns"].split(".", 1)[1], "batchSize": MAXROWS})
            docs += r["cursor"]["nextBatch"]
            cid = r["cursor"]["id"]
        return docs[:MAXROWS]

    def sql(self, line):
        line = line.strip()
        db = DB or "test"
        lo = line.lower()
        if not line:
            raise Fail("empty command")
        if lo == "ping":
            self.run(db, {"ping": 1})
            return [{"pong": "PONG"}]
        if lo in ("show dbs", "show databases"):
            return [{"database": d["name"], "sizeOnDisk": d.get("sizeOnDisk")} for d in self.run("admin", {"listDatabases": 1})["databases"]]
        if lo in ("show collections", "show tables"):
            return [{"collection": c["name"]} for c in self.cur(db, self.run(db, {"listCollections": 1})) if not c["name"].startswith("system.")]
        m = re.match(r"^db\.(\w+)\.find\((.*?)\)(?:\.limit\((\d+)\))?\s*;?$", line, re.S)
        if m:
            line = "find %s %s%s" % (m.group(1), m.group(2) or "{}", " limit %s" % m.group(3) if m.group(3) else "")
            lo = line.lower()
        m = re.match(r"^(find|count|indexes)\s*(.*)$", line, re.I | re.S)
        if not m:
            if lo.startswith("select"):
                raise Fail("MongoDB: use `find collection` (not SQL SELECT)")
            raise Fail("MongoDB: find|count|indexes <collection> [{filter}] [limit N] · show dbs · show collections · ping")
        verb, rest = m.group(1).lower(), m.group(2).strip()
        mm = re.match(r"^([^\s{]*)\s*(.*)$", rest, re.S)
        coll, rest = dec(mm.group(1)), mm.group(2)
        if verb == "indexes":
            if not coll:
                raise Fail("indexes <collection>")
            return [{"index": json.dumps(i, ensure_ascii=False)} for i in self.cur(db, self.run(db, {"listIndexes": coll}))]
        if not coll:
            raise Fail("%s <collection>" % verb)
        filt, limit = {}, 100
        if rest.startswith("{"):
            e = self.obj_end(rest)
            filt = self.jdoc(rest[:e + 1])
            rest = rest[e + 1:].strip()
        lm = re.search(r"(?:limit\s+|^)(\d+)\s*$", rest, re.I)
        if lm:
            limit = int(lm.group(1))
        if verb == "count":
            r = self.run(db, {"count": coll, "query": filt})
            return [{"count": int(r["n"])}]
        r = self.run(db, {"find": coll, "filter": filt, "limit": limit, "batchSize": min(limit, MAXROWS)})
        return self.flat(self.cur(db, r))

    def dbs(self):
        return [d["name"] for d in self.run("admin", {"listDatabases": 1})["databases"]]

    def schemas(self, db):
        return ["collections"]

    def tables(self, p):
        db = p.split(".")[0]
        return sorted(enc(c["name"]) for c in self.cur(db, self.run(db, {"listCollections": 1})) if not c["name"].startswith("system."))

    def columns(self, p):
        db, coll = p.split(".")[0], dec(p.rsplit(".", 1)[-1])
        docs = self.cur(db, self.run(db, {"find": coll, "limit": 20}))
        seen = {}
        for d in docs:
            for k, v in d.items():
                seen.setdefault(k, type(v).__name__)
        return ["%s|%s" % (k, t) for k, t in seen.items()]

    def browse(self, p):
        return "find %s {} limit 100" % dec(p.rsplit(".", 1)[-1])


# ---- SQL Server (sqlcmd) --------------------------------------------------------------------------------------
class Mssql:
    _odbc = {}

    @classmethod
    def odbc(cls, exe):
        """True for the ODBC mssql-tools sqlcmd (needs different flags than go-sqlcmd), False for go-sqlcmd."""
        if exe not in cls._odbc:
            try:
                r = subprocess.run([exe, "-?"], capture_output=True, text=True, timeout=20)
                cls._odbc[exe] = "SQL Server Command Line Tool" in (r.stdout + r.stderr)
            except Exception:
                cls._odbc[exe] = False
        return cls._odbc[exe]

    def base_args(self, db=None):
        exe = E("ZE_SQLCMD") or "sqlcmd"
        port = PORT or "1433"
        odbc = self.odbc(exe)
        # ODBC sqlcmd: -W and -y are mutually exclusive and -y 0 drops the header, so it pads to 8000 (cells stripped in exec_raw)
        args = [exe, "-S", "%s,%s" % (HOST or "127.0.0.1", port)] + ([] if odbc else ["-W"]) + ["-s", "\t", "-w", "65535", "-y", "8000", "-b"]
        if USER:
            args += ["-U", USER]
        else:
            args += ["-E"]
        if db or DB:
            args += ["-d", db or DB]
        # tls: require = encrypted, certificate not verified; verify-ca / verify-full = encrypted + verified against the
        # system CA store; disable = no encryption requested; unset = driver default (trust the server certificate)
        if TLS == "require":
            args += ["-Nm", "-C"]
        elif TLS in ("verify-ca", "verify-full"):
            args += ["-Nm"]
        elif TLS == "disable":
            args += ["-No"] if odbc else ["-Ndisable"]
        else:
            args += ["-C"]
        env = dict(os.environ)
        if PASS:
            env["SQLCMDPASSWORD"] = PASS
        if CA:
            env["SSL_CERT_FILE"] = CA  # go-sqlcmd (Go) and the ODBC driver (OpenSSL) both read it; no client certificates for SQL logins
        return args, env

    def exec_raw(self, q, db=None):
        if E("ZE_QUERY_ID"):
            q = "/* %s */ %s" % (E("ZE_QUERY_ID"), q)  # lets job_cancel find the session in sys.dm_exec_sql_text
        args, env = self.base_args(db)
        args += ["-Q", q]
        try:
            r = subprocess.run(args, capture_output=True, text=True, env=env, timeout=120)
        except FileNotFoundError:
            raise Fail("sqlcmd not found: install mssql-tools18 (or go-sqlcmd) and put it on PATH")
        if r.returncode != 0:
            msg = (r.stdout + r.stderr).strip()
            i = msg.find("Msg ")
            raise Fail((msg[i:] if i >= 0 else msg)[:500])
        lines = r.stdout.splitlines()
        if self.odbc(args[0]):
            lines = ["\t".join(c.strip() for c in ln.split("\t")) for ln in lines]
        return lines

    def run(self, q, db=None):
        lines = self.exec_raw(q, db)
        grid = len(lines) > 1 and lines[1].strip() != "" and set(lines[1].strip()) <= set("-\t")
        if not grid and (not lines or not lines[0].strip() or lines[0].startswith("(")):
            return [{"status": "OK"}] if all(not x.strip() or x.startswith("(") for x in lines) else []
        hdr = [h.strip() or "col%d" % (i + 1) for i, h in enumerate(lines[0].split("\t"))]
        rows = []
        for ln in lines[2:]:
            if not ln.strip() or re.fullmatch(r"\(\d+ rows? affected\)", ln.strip()):
                break
            cells = ln.split("\t")
            rows.append({h: (None if c == "NULL" else self.num(c)) for h, c in zip(hdr, cells)})
        return rows

    def run_json(self, q):
        """SELECT through FOR JSON: typed values and real NULLs (go-sqlcmd prints NULL cut to the column width)."""
        w = ("SET NOCOUNT ON; DECLARE @j nvarchar(max) = ISNULL((%s FOR JSON PATH, INCLUDE_NULL_VALUES), N''); "
             "WITH n AS (SELECT 0 AS i UNION ALL SELECT i + 1 FROM n WHERE i < (LEN(@j) - 1) / 1900) "
             "SELECT i, CONVERT(varchar(max), CAST(SUBSTRING(@j, i * 1900 + 1, 1900) AS varbinary(max)), 2) AS c FROM n ORDER BY i OPTION (MAXRECURSION 0)") % q
        lines = self.exec_raw(w)
        hexs = []
        for ln in lines[2:]:
            if not ln.strip() or re.fullmatch(r"\(\d+ rows? affected\)", ln.strip()):
                break
            cells = ln.split("\t")
            if len(cells) > 1:
                hexs.append(cells[1])
        txt = bytes.fromhex("".join(hexs)).decode("utf-16-le")
        return json.loads(txt) if txt.strip() else []

    @staticmethod
    def num(c):
        if re.fullmatch(r"-?\d+", c):
            return int(c)
        if re.fullmatch(r"-?\d+\.\d+", c):
            return float(c)
        return c

    def sql(self, q):
        if re.match(r"(?is)^\s*(select|with)\b", q) and ";" not in q and "--" not in q:
            try:
                return self.run_json(q)
            except (Fail, ValueError):
                pass  # unnamed / duplicate columns, SELECT INTO, ...: plain text output
        return self.run(q)

    def col1(self, q, db=None):
        return [str(list(r.values())[0]) for r in self.run(q, db)]

    def dbs(self):
        return self.col1("SELECT name FROM sys.databases ORDER BY name")

    def schemas(self, db):
        return self.col1("SELECT name FROM sys.schemas ORDER BY name", db)

    def tables(self, p):
        db, sc = p.split(".")[-2:] if "." in p else (DB, p)
        return self.col1("SELECT table_name FROM INFORMATION_SCHEMA.TABLES WHERE table_schema='%s' ORDER BY 1" % sc.replace("'", "''"), db)

    def columns(self, p):
        db, sc, t = p.split(".")[-3:]
        return ["%s|%s" % (r["column_name"], r["data_type"]) for r in self.run("SELECT column_name, data_type FROM INFORMATION_SCHEMA.COLUMNS WHERE table_schema='%s' AND table_name='%s' ORDER BY ordinal_position" % (sc, t), db)]

    def browse(self, p):
        return "SELECT TOP 200 * FROM %s;" % ".".join(p.split(".")[-2:])

    # ---- dump / restore (T-SQL script with GO batches; tables, data, indexes, foreign keys, views) -------------
    NUMERIC = {"int", "bigint", "smallint", "tinyint", "decimal", "numeric", "bit"}
    BINARY = {"binary", "varbinary", "image", "timestamp", "rowversion"}
    WHEN = {"datetime": 126, "smalldatetime": 126, "datetime2": 126, "date": 126, "time": 126, "datetimeoffset": 121}

    @staticmethod
    def qi(n):
        return "[" + str(n).replace("]", "]]") + "]"

    def ty(self, r):
        t, ml, pr, sc = r["tname"], r["max_length"], r["prec"], r["scale"]
        if t in ("char", "varchar", "binary", "varbinary"):
            return "%s(%s)" % (t, "max" if ml == -1 else ml)
        if t in ("nchar", "nvarchar"):
            return "%s(%s)" % (t, "max" if ml == -1 else ml // 2)
        if t in ("decimal", "numeric"):
            return "%s(%s,%s)" % (t, pr, sc)
        if t in ("datetime2", "time", "datetimeoffset"):
            return "%s(%s)" % (t, sc)
        if t == "timestamp":
            return "rowversion"
        return t

    def lit(self, r):
        c, t = self.qi(r["name"]), r["tname"]
        if t in self.NUMERIC:
            e = "CONVERT(varchar(64), %s)" % c
        elif t == "float":
            e = "CONVERT(varchar(64), %s, 3)" % c
        elif t == "real":
            e = "CONVERT(varchar(64), %s, 1)" % c
        elif t in ("money", "smallmoney"):
            e = "CONVERT(varchar(64), %s, 2)" % c
        elif t in self.BINARY:
            e = "CONVERT(varchar(max), %s, 1)" % c
        elif t in self.WHEN:
            e = "'''' + CONVERT(varchar(40), %s, %d) + ''''" % (c, self.WHEN[t])
        else:
            x = "REPLACE(CONVERT(nvarchar(max), %s), '''', '''''')" % c
            for n in (13, 10, 9):
                x = "REPLACE(%s, NCHAR(%d), N''' + NCHAR(%d) + N''')" % (x, n, n)
            e = "N'N''' + %s + N''''" % x
        return "ISNULL(%s, 'NULL')" % e

    def dump(self, path, schema_only):
        out = ["-- zap studio SQL Server dump of database %s" % (DB or "?"), "SET NOCOUNT ON", "GO"]
        tabs = self.run("SELECT s.name AS sch, t.name AS tab, t.object_id AS oid FROM sys.tables t JOIN sys.schemas s ON s.schema_id = t.schema_id WHERE t.is_ms_shipped = 0 ORDER BY t.object_id")
        if tabs == [{"status": "OK"}]:
            tabs = []
        for sch in sorted({t["sch"] for t in tabs if t["sch"] != "dbo"}):
            out += ["IF SCHEMA_ID(N'%s') IS NULL EXEC(N'CREATE SCHEMA %s')" % (sch, self.qi(sch)), "GO"]
        for t in tabs:
            full = "%s.%s" % (self.qi(t["sch"]), self.qi(t["tab"]))
            cols = self.run("SELECT c.name AS name, ty.name AS tname, c.max_length AS max_length, c.precision AS prec, c.scale AS scale, c.is_nullable AS nullable, c.is_identity AS ident, c.is_computed AS comp, ISNULL(CAST(ic.seed_value AS varchar(40)), '') AS seed, ISNULL(CAST(ic.increment_value AS varchar(40)), '') AS inc, ISNULL(dc.definition, '') AS dflt FROM sys.columns c JOIN sys.types ty ON ty.user_type_id = c.user_type_id LEFT JOIN sys.identity_columns ic ON ic.object_id = c.object_id AND ic.column_id = c.column_id LEFT JOIN sys.default_constraints dc ON dc.parent_object_id = c.object_id AND dc.parent_column_id = c.column_id WHERE c.object_id = %d ORDER BY c.column_id" % t["oid"])
            cols = [c for c in cols if not c["comp"]]
            defs = []
            for c in cols:
                d = "  %s %s" % (self.qi(c["name"]), self.ty(c))
                if c["ident"]:
                    d += " IDENTITY(%s,%s)" % (c["seed"] or 1, c["inc"] or 1)
                d += " NULL" if c["nullable"] else " NOT NULL"
                if c["dflt"]:
                    d += " DEFAULT " + c["dflt"]
                defs.append(d)
            pk = self.run("SELECT i.name AS iname, c.name AS cname, i.type_desc AS tdesc, ic.is_descending_key AS d FROM sys.indexes i JOIN sys.index_columns ic ON ic.object_id = i.object_id AND ic.index_id = i.index_id JOIN sys.columns c ON c.object_id = ic.object_id AND c.column_id = ic.column_id WHERE i.object_id = %d AND i.is_primary_key = 1 ORDER BY ic.key_ordinal" % t["oid"])
            if pk and "iname" in pk[0]:
                defs.append("  CONSTRAINT %s PRIMARY KEY %s (%s)" % (self.qi(pk[0]["iname"]), pk[0]["tdesc"], ", ".join(self.qi(k["cname"]) + (" DESC" if k["d"] else "") for k in pk)))
            out += ["CREATE TABLE %s (\n%s\n)" % (full, ",\n".join(defs)), "GO"]
            if schema_only or not cols:
                continue
            ins = [c for c in cols if c["tname"] not in ("timestamp", "rowversion")]
            if not ins:
                continue
            head = "INSERT INTO %s (%s) VALUES (" % (full, ", ".join(self.qi(c["name"]) for c in ins))
            expr = "CAST(N'%s' AS nvarchar(max)) + %s + N');'" % (head.replace("'", "''"), " + N', ' + ".join(self.lit(c) for c in ins))
            rows = self.run("SELECT %s AS stmt FROM %s" % (expr, full))
            ident = any(c["ident"] for c in ins)
            if ident:
                out += ["SET IDENTITY_INSERT %s ON" % full, "GO"]
            for r in rows:
                if "stmt" in r:
                    if not str(r["stmt"]).endswith(");") or len(str(r["stmt"])) >= 8000:
                        raise Fail("dump stopped: a row of %s is longer than 8000 characters (sqlcmd display limit); use BACKUP DATABASE for such tables" % full)
                    out.append(r["stmt"])
            if ident:
                out += ["GO", "SET IDENTITY_INSERT %s OFF" % full]
            out += ["GO"]
        for ix in self.run("SELECT s.name AS sch, t.name AS tab, i.name AS iname, i.is_unique AS u, i.type_desc AS tdesc, i.object_id AS oid, i.index_id AS xid, ISNULL(i.filter_definition, '') AS filt FROM sys.indexes i JOIN sys.tables t ON t.object_id = i.object_id JOIN sys.schemas s ON s.schema_id = t.schema_id WHERE t.is_ms_shipped = 0 AND i.is_primary_key = 0 AND i.is_unique_constraint = 0 AND i.type IN (1, 2) ORDER BY i.object_id, i.index_id"):
            if "iname" not in ix:
                break
            kc = self.run("SELECT c.name AS cname, ic.is_descending_key AS d, ic.is_included_column AS inc FROM sys.index_columns ic JOIN sys.columns c ON c.object_id = ic.object_id AND c.column_id = ic.column_id WHERE ic.object_id = %d AND ic.index_id = %d ORDER BY ic.is_included_column, ic.key_ordinal" % (ix["oid"], ix["xid"]))
            keys = ", ".join(self.qi(k["cname"]) + (" DESC" if k["d"] else "") for k in kc if not k["inc"])
            inc = ", ".join(self.qi(k["cname"]) for k in kc if k["inc"])
            out += ["CREATE %s%s INDEX %s ON %s.%s (%s)%s%s" % ("UNIQUE " if ix["u"] else "", ix["tdesc"], self.qi(ix["iname"]), self.qi(ix["sch"]), self.qi(ix["tab"]), keys, " INCLUDE (%s)" % inc if inc else "", " WHERE " + ix["filt"] if ix["filt"] else ""), "GO"]
        for fk in self.run("SELECT f.name AS fname, f.object_id AS fid, ps.name AS psch, pt.name AS ptab, rs.name AS rsch, rt.name AS rtab, f.delete_referential_action_desc AS dact, f.update_referential_action_desc AS uact FROM sys.foreign_keys f JOIN sys.tables pt ON pt.object_id = f.parent_object_id JOIN sys.schemas ps ON ps.schema_id = pt.schema_id JOIN sys.tables rt ON rt.object_id = f.referenced_object_id JOIN sys.schemas rs ON rs.schema_id = rt.schema_id ORDER BY f.object_id"):
            if "fname" not in fk:
                break
            kc = self.run("SELECT pc.name AS pcol, rc.name AS rcol FROM sys.foreign_key_columns k JOIN sys.columns pc ON pc.object_id = k.parent_object_id AND pc.column_id = k.parent_column_id JOIN sys.columns rc ON rc.object_id = k.referenced_object_id AND rc.column_id = k.referenced_column_id WHERE k.constraint_object_id = %d ORDER BY k.constraint_column_id" % fk["fid"])
            act = ""
            if fk["dact"] != "NO_ACTION":
                act += " ON DELETE " + fk["dact"].replace("_", " ")
            if fk["uact"] != "NO_ACTION":
                act += " ON UPDATE " + fk["uact"].replace("_", " ")
            out += ["ALTER TABLE %s.%s ADD CONSTRAINT %s FOREIGN KEY (%s) REFERENCES %s.%s (%s)%s" % (self.qi(fk["psch"]), self.qi(fk["ptab"]), self.qi(fk["fname"]), ", ".join(self.qi(k["pcol"]) for k in kc), self.qi(fk["rsch"]), self.qi(fk["rtab"]), ", ".join(self.qi(k["rcol"]) for k in kc), act), "GO"]
        for v in self.run("SELECT v.object_id AS oid FROM sys.views v WHERE v.is_ms_shipped = 0 ORDER BY v.object_id"):
            if "oid" not in v:
                break
            h = self.run("SELECT CONVERT(varchar(max), CAST(m.definition AS varbinary(max)), 2) AS h FROM sys.sql_modules m WHERE m.object_id = %d" % v["oid"])
            if h and h[0].get("h"):
                out += [bytes.fromhex(str(h[0]["h"])).decode("utf-16-le").strip(), "GO"]
        with open(path, "w", encoding="utf-8") as f:
            f.write("\n".join(out) + "\n")
        return "dumped mssql database %s to %s (%d bytes)" % (DB, path, os.path.getsize(path))

    def restore(self, path):
        args, env = self.base_args()
        try:
            r = subprocess.run(args + ["-i", path], capture_output=True, text=True, env=env, timeout=600)
        except FileNotFoundError:
            raise Fail("sqlcmd not found: install mssql-tools18 (or go-sqlcmd) and put it on PATH")
        if r.returncode != 0:
            raise Fail("restore failed: " + (r.stdout + r.stderr).strip()[:400])
        return "restored %s into the active mssql database" % path


DRIVERS = {"chhttp": ChHttp, "elasticsearch": Es, "trino": Trino, "bigquery": Bq, "snowflake": Snow, "redis": Redis, "mongo": Mongo, "mssql": Mssql}


def main(argv):
    if len(argv) < 3 or argv[1] not in DRIVERS:
        print("usage: engines.py %s sql FILE | dbs | schemas DB | tables PATH | columns PATH | browse PATH" % "|".join(DRIVERS), file=sys.stderr)
        return 2
    e = DRIVERS[argv[1]]()
    cmd, arg = argv[2], (argv[3] if len(argv) > 3 else "")
    try:
        if cmd == "sql":
            q = "\n".join(l for l in open(arg).read().splitlines() if not l.lstrip().startswith("--"))
            q = re.sub(r"^\s*/\*.*?\*/\s*", "", q, flags=re.S)  # Studio's job tag
            q = q.strip()
            if argv[1] in ("chhttp", "trino", "bigquery", "snowflake", "mssql"):
                q = q.rstrip(";") if argv[1] != "chhttp" else q
            print(json.dumps(e.sql(q), ensure_ascii=False))
        elif cmd == "browse":
            print(e.browse(arg))
        elif cmd == "dump" and hasattr(e, "dump"):
            print(e.dump(arg, len(argv) > 4 and argv[4] == "schema"))
        elif cmd == "restore" and hasattr(e, "restore"):
            print(e.restore(arg))
        elif cmd in ("dbs", "schemas", "tables", "columns"):
            out = getattr(e, cmd)(*([arg] if cmd != "dbs" else []))
            print("\n".join(out))
        else:
            print("unknown command " + cmd, file=sys.stderr)
            return 2
    except Fail as x:
        print(str(x), file=sys.stderr)
        return 1
    except (OSError, ValueError, KeyError, IndexError) as x:
        print("%s: %s" % (type(x).__name__, x), file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
