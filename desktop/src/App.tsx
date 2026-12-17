import { useCallback, useEffect, useState } from "react";
import {
  asGrid,
  ping,
  runSql,
  status,
  type IntentReply,
  type LatticeTarget,
} from "./lattice";

const DEFAULT_SQL = `SHOW METRICS;
-- or:
-- CREATE TABLE users (id i64, amt i64);
-- INSERT INTO users (id, amt) VALUES (1, 100);
-- SELECT amt FROM users WHERE id = 1;`;

export function App() {
  const [host, setHost] = useState("127.0.0.1");
  const [port, setPort] = useState(17540);
  const [sql, setSql] = useState(DEFAULT_SQL);
  const [busy, setBusy] = useState(false);
  const [link, setLink] = useState<"idle" | "ok" | "err">("idle");
  const [linkMsg, setLinkMsg] = useState("not connected");
  const [reply, setReply] = useState<IntentReply | null>(null);
  const [error, setError] = useState<string | null>(null);

  const target: LatticeTarget = { host, port };

  const onConnect = useCallback(async () => {
    setBusy(true);
    setError(null);
    try {
      const pong = await ping(target);
      if (!pong.ok && pong.pong !== true) {
        throw new Error(pong.error || "ping failed");
      }
      const st = await status(target);
      setLink("ok");
      setLinkMsg(
        st.metrics
          ? `connected · lsn ${(st.metrics as { next_lsn?: number }).next_lsn ?? "?"}`
          : "connected",
      );
      setReply(st);
    } catch (e) {
      setLink("err");
      setLinkMsg(e instanceof Error ? e.message : String(e));
    } finally {
      setBusy(false);
    }
  }, [host, port]);

  const onRun = useCallback(async () => {
    setBusy(true);
    setError(null);
    try {
      // run first non-comment statement for v1
      const stmt =
        sql
          .split(";")
          .map((s) =>
            s
              .split("\n")
              .filter((l) => !l.trim().startsWith("--"))
              .join("\n")
              .trim(),
          )
          .find((s) => s.length > 0) || sql.trim();
      const out = await runSql(target, stmt);
      if (out.ok === false) {
        throw new Error(out.error || "sql failed");
      }
      setReply(out);
      setLink("ok");
      setLinkMsg("query ok");
    } catch (e) {
      setError(e instanceof Error ? e.message : String(e));
      setLink("err");
      setLinkMsg("query failed");
    } finally {
      setBusy(false);
    }
  }, [host, port, sql]);

  useEffect(() => {
    const onKey = (e: KeyboardEvent) => {
      if ((e.ctrlKey || e.metaKey) && e.key === "Enter") {
        e.preventDefault();
        void onRun();
      }
    };
    window.addEventListener("keydown", onKey);
    return () => window.removeEventListener("keydown", onKey);
  }, [onRun]);

  const grid = reply ? asGrid(reply) : null;

  return (
    <div className="app">
      <header className="topbar">
        <div className="brand">
          Zap <span>Studio</span>
        </div>
        <div className="connect">
          <label>
            Host
            <input value={host} onChange={(e) => setHost(e.target.value)} />
          </label>
          <label>
            Port
            <input
              value={port}
              onChange={(e) => setPort(Number(e.target.value) || 17540)}
            />
          </label>
          <button className="btn" disabled={busy} onClick={() => void onConnect()}>
            Connect
          </button>
          <button
            className="btn primary"
            disabled={busy}
            onClick={() => void onRun()}
          >
            Run
          </button>
          <div className={`status ${link}`}>{linkMsg}</div>
        </div>
      </header>

      <main className="studio">
        <section className="panel">
          <div className="panel-h">
            <h2>Console</h2>
            <span className="hint">Ctrl/⌘ + Enter</span>
          </div>
          <textarea
            className="console"
            spellCheck={false}
            value={sql}
            onChange={(e) => setSql(e.target.value)}
          />
          <div className="panel-actions">
            <button className="btn primary" disabled={busy} onClick={() => void onRun()}>
              Execute
            </button>
            <button
              className="btn"
              disabled={busy}
              onClick={() => setSql("SELECT 1")}
            >
              SELECT 1
            </button>
          </div>
        </section>

        <section className="panel">
          <div className="panel-h">
            <h2>Results</h2>
            <span className="hint">{grid?.meta ?? "—"}</span>
          </div>
          <div className="results">
            {error ? (
              <div className="empty" style={{ color: "var(--err)" }}>
                {error}
              </div>
            ) : grid && grid.rows.length ? (
              <table>
                <thead>
                  <tr>
                    {grid.columns.map((c) => (
                      <th key={c}>{c}</th>
                    ))}
                  </tr>
                </thead>
                <tbody>
                  {grid.rows.map((row, i) => (
                    <tr key={i}>
                      {grid.columns.map((c) => (
                        <td key={c}>{String(row[c] ?? "")}</td>
                      ))}
                    </tr>
                  ))}
                </tbody>
              </table>
            ) : (
              <div className="empty">
                Connect to <code>latticed :{port}</code>, then run SQL.
              </div>
            )}
          </div>
          <div className="footer-meta">
            Lattice INTENT · Zap desktop 3.0 alpha · TUI <code>app/</code> is legacy
          </div>
        </section>
      </main>
    </div>
  );
}
