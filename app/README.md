# Zap (Lyn)

**Canonical** keyboard-first Database Studio — implemented as a Lyn app. The Rust workspace at `~/Projects/zap` is **deprecated** for Studio (see [RUST_ARCHIVE.md](RUST_ARCHIVE.md)).

- **Entry:** `main.lyn`
- **UI:** Lyn TUI kit — [docs/TUI.md](../../docs/TUI.md) (`tui_*`, Lyn `Buffer`, crossterm adapter)
- **SQL host:** `sql_*` / `db_*` / `db_tree_*` (neutral — Zap only orchestrates)
- **Map:** [FILEMAP.md](FILEMAP.md) · delete gate [DELETE_RUST_CHECKLIST.md](DELETE_RUST_CHECKLIST.md)
- **Postgres config:** `~/.config/zap/datasources.toml`

## Run

```bash
cd ~/Projects/lyn
cargo build -p lync
./target/debug/lync --run apps/zap/main.lyn
# Home: Enter studio · Tab · t theme · q
# Studio: Explorer/Structure/Console/Results · F5/r · Enter cell modal · y yank · P palette · h Home
```

Dump / CI:

```bash
LYN_TUI=dump ./target/debug/lync --run apps/zap/main.lyn
cargo test -p lyn --test zap_app
```

## Out of scope (for now)

Full IDE mirrors (`ide_git` / `ide_lsp` / …) stay stubs. Exec/apply: **postgres / mysql / sqlite** CLIs; Explorer tree still PG-shaped for non-PG.
