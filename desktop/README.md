# Zap Desktop (3.0 alpha)

**Legacy Tauri/React bridge** — product SSOT moved to [`../studio/`](../studio/) (lyn-gui). This folder remains for browser-dev / Tauri experiments. Speaks **Lattice INTENT** over TCP to `latticed`.

| Layer | Path |
|-------|------|
| UI SSOT | `desktop/` (this folder) |
| Legacy TUI | `../app/**/*.lyn` (Zap 2.x) |
| Engine | [Lyn-DB / Lattice](https://github.com/tobbikz/Lyn-DB) |

## Run

```bash
# terminal A — Lattice daemon
export LAT_HOME=/tmp/lattice_studio
python3 ~/Projects/Lyn-DB/tools/latticed.py --port 17540 --home "$LAT_HOME"

# terminal B — UI
cd ~/Projects/zap/desktop
npm install

# Browser Studio (works now; Vite proxies INTENT TCP):
npm run dev            # http://127.0.0.1:1420  → open in Firefox

# Native window (Tauri) — needs webkit2gtk on Linux:
#   Arch: sudo pacman -S webkit2gtk-4.1
npm run desktop:dev
```

TCP smoke without UI:

```bash
python3 ~/Projects/Lyn-DB/tools/intent_tcp_client.py --kind chat.ping
python3 ~/Projects/Lyn-DB/tools/intent_tcp_client.py --kind zap.sql --sql 'SHOW METRICS'
```

## Stack

Tauri 2 · React · Vite · Syne + IBM Plex Mono · graphite / copper
