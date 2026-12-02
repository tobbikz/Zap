# Zap → Lyn rewrite (this repo)

**Decision:** rewrite **this** product tree in Lyn — not a parallel app forever under `lyn/apps/zap`.

| Layer | Location |
|-------|----------|
| Product UX (`.lyn`) | [`app/`](app/) |
| Thin binary | [`crates/zap`](crates/zap/) → `zap_host::register()` + `lyn::run_path` |
| Host bridge only (Rust) | `../lyn/crates/zap-host` — CLI/drivers/TLS/heap via HostCall; **no product logic** |
| Language engine | `../lyn` (`.rs` = VM/parser/stdlib kits, not Zap features) |
| Old Rust IDE | [`archive/rust-v1/`](archive/rust-v1/) |

## Port order (dogfood pressure)

1. Home + Studio shell (done seed from Lyn dense port)
2. Explorer / Structure / Console / Results parity vs archive
3. Multi-engine + grid edit/apply from `archive/rust-v1/crates/ide-db`
4. Agents / sessions / term — only if still needed after Lyn kits

Each gap → feature in `app/` or kit in `zap-host` → test. See Lyn [AGENT_STANDARDS_LOOP.md](../lyn/docs/AGENT_STANDARDS_LOOP.md).
