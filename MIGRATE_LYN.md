# Zap → Lyn rewrite

**Decision:** Studio is a **Lyn app**. Dogfood with **`lync`**, not a Zap Cargo product surface.

| Layer | Location |
|-------|----------|
| Product UX (`.lyn`) | [`app/`](app/) — SSOT in this repo; keep `lyn/apps/zap` synced |
| Run | `lync --run apps/zap/main.lyn` (from `~/Projects/lyn`) |
| OS primitives | Lyn `process_cli` (`cli_run_env` / `env_get` / …) |
| Language + TUI | `~/Projects/lyn` (`lyn` / `lync` / `lyn-tui`) |
| Thin `crates/zap` | **Deprecated** for Studio — OS-kit launcher only |
| **zap-host** / Rust v1 archive | **Removed** from tree (git history / tags if needed) |

## Docs

- [app/README.md](app/README.md) — run + scope
- [app/ARCHITECTURE.md](app/ARCHITECTURE.md) — mermaid maps
- [app/FILEMAP.md](app/FILEMAP.md) — live modules

## Check

```bash
cd ~/Projects/lyn
cargo build -p lync
LYN_TUI=dump ./target/debug/lync --run apps/zap/main.lyn
cargo test -p lyn --test zap_app
```
