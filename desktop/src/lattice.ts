/** Lattice INTENT client — desktop talks TCP via Tauri command (or HTTP fallback in browser). */

export type IntentMsg = {
  kind: string;
  sql?: string;
  body?: string;
};

export type IntentReply = {
  ok?: boolean;
  error?: string;
  kind?: string;
  pong?: boolean;
  result?: unknown;
  [key: string]: unknown;
};

export type LatticeTarget = {
  host: string;
  port: number;
};

declare global {
  interface Window {
    __TAURI__?: unknown;
  }
}

async function invokeIntent(
  target: LatticeTarget,
  msg: IntentMsg,
): Promise<IntentReply> {
  if (window.__TAURI__) {
    const { invoke } = await import("@tauri-apps/api/core");
    return invoke<IntentReply>("lattice_intent", {
      host: target.host,
      port: target.port,
      message: msg,
    });
  }
  // Dev-without-Tauri: hit local Python one-shot (same wire semantics)
  const res = await fetch("/__lattice_dev", {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify({ ...target, message: msg }),
  });
  if (!res.ok) {
    throw new Error(await res.text());
  }
  return res.json();
}

export async function ping(target: LatticeTarget): Promise<IntentReply> {
  return invokeIntent(target, { kind: "chat.ping" });
}

export async function status(target: LatticeTarget): Promise<IntentReply> {
  return invokeIntent(target, { kind: "zap.status" });
}

export async function runSql(
  target: LatticeTarget,
  sql: string,
): Promise<IntentReply> {
  return invokeIntent(target, { kind: "zap.sql", sql });
}

export function asGrid(reply: IntentReply): {
  columns: string[];
  rows: Record<string, unknown>[];
  meta: string;
} {
  const result = reply.result as Record<string, unknown> | undefined;
  if (result && Array.isArray(result.result) && result.result[0] && typeof result.result[0] === "object") {
    const rows = result.result as Record<string, unknown>[];
    return {
      columns: Object.keys(rows[0]),
      rows,
      meta: String(result.ok ?? "select"),
    };
  }
  if (result && typeof result === "object") {
    const keys = Object.keys(result).filter((k) => k !== "ok");
    if (keys.length) {
      return {
        columns: ["key", "value"],
        rows: keys.map((k) => ({
          key: k,
          value:
            typeof result[k] === "object"
              ? JSON.stringify(result[k])
              : result[k],
        })),
        meta: String(result.ok ?? "ok"),
      };
    }
  }
  return {
    columns: ["raw"],
    rows: [{ raw: JSON.stringify(reply, null, 2) }],
    meta: reply.ok ? "ok" : "error",
  };
}
