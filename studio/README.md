# Zap Studio 3.x (own-drawn UI, Lyn)

**SSOT for desktop Studio** — product code is `.lyn` ([Lyn #530](https://github.com/tobbikz/Lyn/issues/530), [#531](https://github.com/tobbikz/Lyn/issues/531)).
Every pixel is painted from Lyn (`std/gui` + `std/ui` kits over the `lyn_gui_cli` host); the window is only a GTK shell for
input/clipboard/dialogs — no stock widgets, no CSS theme.

| Piece | Role |
|-------|------|
| `studio.lyn` | The app: painted title bar, action bar (Connect / Open / Save / Run), Explorer (databases), query editor, results pane, status bar |
| `lattice.lyn` | Lattice INTENT door (`ping`, `sql`, `databases`, `pretty`) + line helpers |
| `lattice.sh` | OS helper only: quoting, `jq`, the python wire client (`sh_eval` rejects shell metacharacters on purpose) |
| `../scripts/zap_studio.sh` | Launcher: builds the gui host, starts `latticed` if needed, runs `studio.lyn` |
| `../scripts/zap_studio_smoke.sh` | Headless smoke against a real `latticed` (sim input + PNG snapshot) |
| `../desktop/` | Legacy Tauri/React bridge (browser/dev only) |

## Run

```bash
scripts/zap_studio.sh              # real window (needs a display)
scripts/zap_studio_smoke.sh        # headless smoke
```

Keys: `Ctrl+R` run · `Ctrl+O` open SQL · `Ctrl+S` save SQL · `Ctrl+Q` quit · `Tab` / `Shift+Tab` focus · click a database to run `SHOW TABLES FROM <db>`.

Needs the Lyn toolchain from `feat/aot-rec-par-wins` ([Lyn PR #523](https://github.com/tobbikz/Lyn/pull/523)): eval `str_slice` / `str_contains`, imports via `$LYN_ROOT/std`, and `bash $LYN_ROOT/scripts/build_gui.sh` for the host.
Env: `LYN_ROOT` `LYN_BIN` `LAT_HOST` `LAT_PORT` `LAT_HOME` `LAT_DAEMON` `LAT_INTENT_CLIENT`.

## Known limits (honest status — bar: `studio-own-ui`, NOT Zap Studio 1:1)

- Explorer lists databases only (no schema/table tree yet); results are pretty-printed JSON text, not a grid.
- One statement per Run; the Lattice engine supports the SQL subset in `Lyn-DB/tools/foundation.py`.
- Verified headless (smoke + screenshot). Not yet verified in a live window on this machine.
