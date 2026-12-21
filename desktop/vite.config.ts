import { defineConfig, type Plugin } from "vite";
import react from "@vitejs/plugin-react";
import net from "node:net";

const host = process.env.TAURI_DEV_HOST;

/** Browser-dev fallback: POST /__lattice_dev → TCP latticed (same as Tauri command). */
function latticeDevProxy(): Plugin {
  return {
    name: "lattice-dev-proxy",
    configureServer(server) {
      server.middlewares.use("/__lattice_dev", (req, res) => {
        if (req.method !== "POST") {
          res.statusCode = 405;
          res.end("POST only");
          return;
        }
        const chunks: Buffer[] = [];
        req.on("data", (c) => chunks.push(c));
        req.on("end", () => {
          try {
            const body = JSON.parse(Buffer.concat(chunks).toString("utf8"));
            const h = body.host || "127.0.0.1";
            const p = Number(body.port || 17540);
            const msg = JSON.stringify(body.message || { kind: "chat.ping" }) + "\n";
            const sock = net.connect({ host: h, port: p }, () => {
              sock.write(msg);
            });
            let buf = "";
            sock.setEncoding("utf8");
            sock.on("data", (d) => {
              buf += d;
              if (buf.includes("\n")) {
                const line = buf.split("\n", 1)[0];
                res.setHeader("Content-Type", "application/json");
                res.end(line);
                sock.end();
              }
            });
            sock.on("error", (e) => {
              res.statusCode = 502;
              res.end(String(e));
            });
          } catch (e) {
            res.statusCode = 400;
            res.end(String(e));
          }
        });
      });
    },
  };
}

export default defineConfig({
  plugins: [react(), latticeDevProxy()],
  clearScreen: false,
  server: {
    port: 1420,
    strictPort: true,
    host: host || false,
    hmr: host ? { protocol: "ws", host, port: 1421 } : undefined,
    watch: { ignored: ["**/src-tauri/**"] },
  },
});
