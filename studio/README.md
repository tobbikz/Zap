# Zap Studio 3.x (lyn-gui)

**SSOT for desktop Studio.** Product chrome + INTENT loop — not TUI, not React-as-SSOT ([Lyn #530](https://github.com/tobbikz/Lyn/issues/530), [#531](https://github.com/tobbikz/Lyn/issues/531)).

| Piece | Role |
|-------|------|
| `gui_door.lyn` | Lyn → `lyn_gui_cli --send` (session) |
| `intent.lyn` | Lyn → Lattice TCP INTENT client |
| `chrome.jsonl` | Reference chrome ops (launcher builds live IDs) |
| `theme.css` | GTK CSS — airy radii, graphite/copper |
| `../scripts/zap_studio.sh` | Host loop: lyn-gui session + Connect/Run/Quit |
| `../desktop/` | Legacy Tauri/React bridge (kept for browser/dev) |

## Run

```bash
# interactive (needs display + GTK)
./scripts/zap_studio.sh

# headless smoke
./scripts/zap_studio_smoke.sh
```

Env: `LAT_HOST` `LAT_PORT` `LAT_HOME` `LYN_ROOT` `LYN_GUI_SOCK` `ZAP_STUDIO_DUMP=1`.

## Flow

```
zap_studio.sh
  ├─ lyn_gui_cli --serve SOCK   (Lyn GUI Studio bar)
  ├─ latticed :PORT             (if not already up)
  └─ event loop → INTENT chat.ping / zap.sql
```
