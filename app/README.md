# Zap app (Lyn sources)

This directory is the **Lyn product tree** (`*.lyn`).

**Full product docs (run, architecture, keys, themes):** see the repository [README.md](../README.md).

```bash
cd ~/Projects/lyn
cargo build -p lync
./target/debug/lync --run apps/zap/main.lyn
# or: ./target/debug/lync --run ~/Projects/zap/app/main.lyn
```

| Paths | Role |
|-------|------|
| `main.lyn` / `app.lyn` | Entry + TUI loop |
| `studio.lyn` `tree.lyn` `keymap.lyn` `theme.lyn` … | Studio core |
| `ide_core.lyn` | Pane / product helpers |
| `ide_db/**` | DB depth |
| `_*.lyn` / `qa_*.lyn` | Local probes |
