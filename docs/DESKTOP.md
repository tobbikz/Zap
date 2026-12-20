# Zap Desktop 3.0

**Product direction:** Studio is a **desktop app**, not a TUI.

| Generation | SSOT | Shell |
|------------|------|-------|
| **3.x (now)** | [`studio/`](../studio/) | **own-drawn Lyn UI (std/gui + std/ui)** + Lattice INTENT TCP |
| **3.x bridge** | [`desktop/`](../desktop/) | Tauri 2 + React (legacy / browser-dev) |
| **2.x (legacy)** | [`app/**/*.lyn`](../app/) | Lyn + lyn-tui |

## Architecture

```
Zap Studio (own-drawn UI)
    │  TCP JSONL INTENT
    ▼
latticed :17540  (Lyn-DB)
    │
    ▼
LAT_HOME store
```

Law: product UI authoring stays on Lyn ([#530](https://github.com/tobbikz/Lyn/issues/530)). Toolkit: own-draw kit (std/ui) ([#531](https://github.com/tobbikz/Lyn/issues/531)).

## Quick start

```bash
./scripts/zap_studio.sh          # interactive
./scripts/zap_studio_smoke.sh    # headless
```

See [`studio/README.md`](../studio/README.md). Tauri notes remain in [`desktop/README.md`](../desktop/README.md).
