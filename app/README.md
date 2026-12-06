# Zap (Lyn)

Canonical keyboard-first Database Studio — implemented as a **Lyn app**. The Rust workspace at `~/Projects/zap` is **deprecated for Studio** (see [RUST_ARCHIVE.md](RUST_ARCHIVE.md)).

- **Entry:** [`main.lyn`](main.lyn) → `app.run_scripted` (interactive TTY or dump)
- **UI:** Lyn TUI kit — [Lyn `docs/TUI.md`](https://github.com/tobbikz/lyn/blob/main/docs/TUI.md) (`tui_*`, Lyn Buffer, crossterm adapter)
- **SQL host:** `sql_*` / `db_*` / `db_tree_*` (neutral — Zap only orchestrates)
- **Map:** [FILEMAP.md](FILEMAP.md) · architecture [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) · delete gate [DELETE_RUST_CHECKLIST.md](DELETE_RUST_CHECKLIST.md)
- **Postgres config:** `~/.config/zap/datasources.toml`

## Run

```bash
cd ~/Projects/lyn
cargo build -p lync
./target/debug/lync --run apps/zap/main.lyn
# Home: Enter studio · Tab · t theme · q
# Studio: Explorer/Structure/Console/Results · F5/r · Enter cell modal · y yank · P palette · h Home
```

Same tree as this repo’s `app/` (keep `lyn/apps/zap` in sync, or pass an absolute path):

```bash
./target/debug/lync --run ~/Projects/zap/app/main.lyn
```

Dump / check:

```bash
LYN_TUI=dump ./target/debug/lync --run apps/zap/main.lyn
cargo test -p lyn --test zap_app
```

**No `cargo run -p zap` for Studio.** The thin `crates/zap` launcher is legacy glue; daily dogfood is **`lync`**.

## Layout (short)

| Path | Role |
|------|------|
| `main.lyn` / `app.lyn` | Entry + paint/event loop |
| `studio.lyn` `tree.lyn` `keymap.lyn` `theme.lyn` … | Studio core (live) |
| `ide_core.lyn` | Product name / pane ids |
| `ide_db/**` | DB deep modules (engines, packs SQL, charts, …) |
| `docs/` | Architecture (mermaid), features, TUI notes |
| `_*.lyn` / `qa_*.lyn` | Local probes — not product surface |

Full diagram: [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md).

## Out of scope (for now)

Code/SSH IDE crates (`git` / `lsp` / `nvim` / …) were dropped — not part of the DB Studio. Exec/apply: **postgres / mysql / sqlite** CLIs; Explorer tree still PG-shaped for non-PG.
