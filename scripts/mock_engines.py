#!/usr/bin/env python3
"""Protocol mocks for the engines that cannot run on a laptop without a cloud account or a JVM stack:
Elasticsearch REST, BigQuery REST (jobs.query + datasets), Snowflake SQL API v2.
They check the request shape (auth header, JSON body, paths) the way the real services do and answer with the documented
response shapes. They prove Studio's HTTP code, NOT the real service: said honestly in the ledger.

  mock_engines.py PORT_ES PORT_BQ PORT_SF
"""
import base64, json, sys, threading
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

LOG = []


class H(BaseHTTPRequestHandler):
    kind = ""

    def log_message(self, *a):
        pass

    def body(self):
        n = int(self.headers.get("Content-Length") or 0)
        return self.rfile.read(n).decode() if n else ""

    def send(self, code, obj):
        t = json.dumps(obj).encode()
        self.send_response(code)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(t)))
        self.end_headers()
        self.wfile.write(t)

    def do_GET(self):
        self.route("GET")

    def do_POST(self):
        self.route("POST")

    def do_PUT(self):
        self.route("PUT")

    def do_DELETE(self):
        self.route("DELETE")

    def route(self, m):
        b = self.body()
        LOG.append((self.kind, m, self.path, b))
        getattr(self, self.kind)(m, self.path, b)


class Es(H):
    kind = "es"

    def es(self, m, p, b):
        want = "Basic " + base64.b64encode(b"elastic:secret").decode()
        if self.headers.get("Authorization") != want:
            return self.send(401, {"error": "security_exception"})
        if p.startswith("/_cat/indices"):
            return self.send(200, [{"index": "logs-2026.12.20"}, {"index": "orders"}, {"index": ".kibana"}])
        if p == "/orders/_mapping":
            return self.send(200, {"orders": {"mappings": {"properties": {"customer": {"type": "keyword"}, "amount": {"type": "float"}, "geo": {"properties": {"lat": {"type": "double"}}}}}}})
        if p.endswith("/_search"):
            return self.send(200, {"hits": {"total": {"value": 2}, "hits": [{"_id": "1", "_source": {"customer": "ana", "amount": 10.5}}, {"_id": "2", "_source": {"customer": "bob", "amount": 20}}]}})
        if p == "/" and m == "GET":
            return self.send(200, {"name": "mock", "version": {"number": "8.0.0"}})
        if m == "PUT" and p == "/newidx":
            return self.send(200, {"acknowledged": True})
        return self.send(404, {"error": "no handler " + p})


class Bq(H):
    kind = "bq"
    polls = 0

    def bq(self, m, p, b):
        if self.headers.get("Authorization") != "Bearer bqtok":
            return self.send(401, {"error": {"message": "bad token"}})
        if p == "/bigquery/v2/projects/proj/queries" and m == "POST":
            q = json.loads(b)
            assert q["useLegacySql"] is False and q["maxResults"] == 500
            if "SLOW" in q["query"]:
                return self.send(200, {"jobComplete": False, "jobReference": {"jobId": "job1"}})
            if "BADSQL" in q["query"]:
                return self.send(200, {"errors": [{"message": "Syntax error at [1:1]"}]})
            return self.send(200, self.result())
        if p.startswith("/bigquery/v2/projects/proj/queries/job1"):
            Bq.polls += 1
            return self.send(200, self.result() if Bq.polls >= 1 else {"jobComplete": False, "jobReference": {"jobId": "job1"}})
        if p.startswith("/bigquery/v2/projects/proj/datasets?"):
            return self.send(200, {"datasets": [{"datasetReference": {"datasetId": "sales"}}, {"datasetReference": {"datasetId": "ops"}}]})
        if p.startswith("/bigquery/v2/projects/proj/datasets/sales/tables?"):
            return self.send(200, {"tables": [{"tableReference": {"tableId": "orders"}}]})
        if p == "/bigquery/v2/projects/proj/datasets/sales/tables/orders":
            return self.send(200, {"schema": {"fields": [{"name": "id", "type": "INTEGER"}, {"name": "customer", "type": "STRING"}]}})
        return self.send(404, {"error": {"message": "no handler " + p}})

    @staticmethod
    def result():
        return {"jobComplete": True, "schema": {"fields": [{"name": "id", "type": "INTEGER"}, {"name": "customer", "type": "STRING"}, {"name": "amount", "type": "FLOAT"}]},
                "rows": [{"f": [{"v": "1"}, {"v": "ana"}, {"v": "10.5"}]}, {"f": [{"v": "2"}, {"v": None}, {"v": "20"}]}]}


class Sf(H):
    kind = "sf"
    polls = 0

    def sf(self, m, p, b):
        if self.headers.get("Authorization") != "Bearer sftok" or self.headers.get("X-Snowflake-Authorization-Token-Type") != "OAUTH":
            return self.send(401, {"message": "Authentication failed", "code": "390303"})
        if p == "/api/v2/statements" and m == "POST":
            q = json.loads(b)
            s = q["statement"].upper()
            if "SLOW" in s:
                return self.send(202, {"code": "333334", "message": "async", "statementHandle": "h1", "statementStatusUrl": "/api/v2/statements/h1"})
            if s.startswith("SHOW DATABASES"):
                return self.ok([("created_on", "timestamp"), ("name", "text")], [["2026", "SALES"], ["2026", "OPS"]])
            if s.startswith("SHOW SCHEMAS IN DATABASE SALES"):
                return self.ok([("created_on", "timestamp"), ("name", "text")], [["2026", "PUBLIC"], ["2026", "INFORMATION_SCHEMA"]])
            if s.startswith("SHOW TABLES IN SCHEMA SALES.PUBLIC"):
                return self.ok([("created_on", "timestamp"), ("name", "text")], [["2026", "ORDERS"]])
            if s.startswith("DESCRIBE TABLE"):
                return self.ok([("name", "text"), ("type", "text")], [["ID", "NUMBER(38,0)"], ["CUSTOMER", "VARCHAR(16777216)"]])
            if s.startswith("BAD"):
                return self.send(422, {"code": "001003", "message": "SQL compilation error", "sqlState": "42000"})
            return self.ok([("ID", "fixed"), ("CUSTOMER", "text"), ("AMOUNT", "real")], [["1", "ana", "10.5"], ["2", None, "20"]])
        if p == "/api/v2/statements/h1":
            return self.ok([("N", "fixed")], [["7"]])
        return self.send(404, {"message": "no handler " + p})

    def ok(self, cols, rows):
        self.send(200, {"code": "090001", "sqlState": "00000", "message": "ok", "statementHandle": "hx",
                        "resultSetMetaData": {"rowType": [{"name": n, "type": t} for n, t in cols], "partitionInfo": [{"rowCount": len(rows)}]}, "data": rows})


def main():
    ports = [int(x) for x in sys.argv[1:4]]
    for port, cls in zip(ports, (Es, Bq, Sf)):
        s = ThreadingHTTPServer(("127.0.0.1", port), cls)
        threading.Thread(target=s.serve_forever, daemon=True).start()
    threading.Event().wait()


if __name__ == "__main__":
    main()
