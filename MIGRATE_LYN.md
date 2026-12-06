# Zap → Lyn rewrite

**Decision:** Studio is a **Lyn app**. Dogfood with **`lync`**, not a Zap Cargo product surface.

| Layer | Location |
|-------|----------|
| Product UX (`.lyn`) | [`app/`](app/) — SSOT in this repo; keep `lyn/apps/zap` synced |
| Run | `lync --run apps/zap/main.lyn` (from `~/Projects/lyn`) |
| OS primitives | Lyn `process_cli` (`cli_run_env` / `env_get` / …) |
| Language + TUI | `~/Projects/lyn` (`lyn` / `lync` / `lyn-tui`) |
| Old Rust IDE | [`archive/rust-v1/`](archive/rust-v1/) |
| Thin `crates/zap` | **Deprecated** for Studio — OS-kit launcher only |
| **zap-host** | **Removed** |

## Docs

- [app/README.md](app/README.md) — run + scope
- [app/docs/ARCHITECTURE.md](app/docs/ARCHITECTURE.md) — mermaid maps
- [app/FILEMAP.md](app/FILEMAP.md) — live vs stub modules

## Check

```bash
cd ~/Projects/lyn
cargo build -p lync
LYN_TUI=dump ./target/debug/lync --run apps/zap/main.lyn
cargo test -p lyn --test zap_app
```
