# Zap → Lyn rewrite (this repo)

**Decision:** rewrite **this** product tree in Lyn — not a parallel app forever under `lyn/apps/zap`.

| Layer | Location |
|-------|----------|
| Product UX (`.lyn`) | [`app/`](app/) |
| Thin binary | [`crates/zap`](crates/zap/) → `lyn::process_cli::ensure_os_kit()` + `lyn::run_path` |
| OS primitives (Rust) | sibling `../lyn` — `cli_run_env` / `env_get` / `read_file_soft` / `ensure_dir` via OS kit |
| Language engine | `../lyn` |
| Old Rust IDE | [`archive/rust-v1/`](archive/rust-v1/) |
| **zap-host** | **removed** — product kits are `.lyn` (`studio`, `conn`, `sql_on`, `tree`, …) |

## Port order (dogfood pressure)

1. Home + Studio shell (host-exit live)
2. Explorer / Structure / Console / Results parity vs archive
3. Multi-engine + grid edit/apply in Lyn
4. Agents / sessions / term — only if still needed after Lyn kits

Each gap → feature in `app/` (not a new Rust product kit). See Lyn [AGENT_STANDARDS_LOOP.md](../lyn/docs/AGENT_STANDARDS_LOOP.md).

```bash
cd ~/Projects/zap && cargo run -p zap -- --check
cargo run -p zap
```
