# Zap Desktop 3.0

**Product direction:** Studio is a **desktop app**, not a TUI.

| Generation | SSOT | Shell |
|------------|------|-------|
| **3.x (now)** | [`desktop/`](../desktop/) | Tauri 2 + React → Lattice INTENT TCP |
| **2.x (legacy)** | [`app/**/*.lyn`](../app/) | Lyn + lyn-tui |

## Architecture

```
Zap Desktop (Tauri)
    │  TCP JSONL INTENT
    ▼
latticed :17540  (Lyn-DB)
    │
    ▼
LAT_HOME store
```

Legacy TUI remains in-repo for reference / SSH workflows; new Studio features land in `desktop/`.

## Quick start

See [`desktop/README.md`](../desktop/README.md).
