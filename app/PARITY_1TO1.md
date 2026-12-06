# Zap Lyn — parity contract (Definition of Done)

**Ultimate DoD:** Database IDE in **pure `.lyn`** with parity to archive DB product.  
**`zap-host` deleted** — thin launcher only. Local mirror: [`archive/rust-v1/`](../archive/rust-v1/).

Bare **engine/Admin parity** still open (mysql/sqlite/cloud deepen). Host-exit architecture: **met**.  
[[goalpost-honesty]]

---

## Architecture (human-signed 2026-12-01; host-exit 2026-12-05)

| Layer | Allowed | Forbidden |
|-------|---------|-----------|
| Zap product (Admin, Studio rules, engines, Explorer, compare, UI flow) | **`.lyn` only** | New Zap-named Rust product crate |
| Language runtime (TUI paint, `cli_run`/`which`, fs) | **Lyn generic kits** | Hiding product logic in OS kit |

**OOS (do not migrate):** Neovim/Code, SSH/RDP sessions, term/agents/lsp/dap.

### Exit `zap-host` — **DONE**

Studio bridge lives in `studio.lyn` / `sql_on.lyn` / `conn.lyn` / `tree.lyn` / `packs.lyn`. `crates/zap` → `ensure_os_kit` + `run_path`.

---

## Scope (product)

| In scope | Out of scope |
|----------|--------------|
| Database Studio (Explorer · Console · Results · Admin · engines) | Neovim / Code (`ide-nvim`) |
| Drivers, dump/restore, schema-diff/data-compare | SSH/RDP (`ide-sessions`) |
| Conn form, grid, explain, charts, DB secrets/oauth | term/agents/lsp/dap as Code IDE |

---

## Bars

| Bar | Meaning | Status |
|-----|---------|--------|
| **A · Dogfood** | Daily PG Studio | **met** |
| **B · Studio 1:1** | Studio/DB shell vs archive | **met** (scripted) |
| **D · Engines / Admin** | Drivers + Admin depth | **in progress** |
| **E · Host exit** | Product = `.lyn`; `zap-host` gone | **met** |
| **DB GitHub parity** | A+B+D **and** E | **partial** (E met; D open) |

---

## D / E progress

| Surface | Status |
|---------|--------|
| Admin SQL SSOT | **`app/ide_db/admin_sql/*.sql`** + **`admin_tree.toml`** (host only reads) |
| Compare SQL | **`app/ide_db/compare_sql/*.sql`** + `compare.lyn` |
| Explorer catalog SQL | **`app/ide_db/explorer_sql/*.sql`** + `explorer.lyn` |
| Lyn indexes | `admin_sql.lyn` / `admin_tree.lyn` / `compare.lyn` / `explorer.lyn` |
| Drivers / sql_on / session_status | still in host (shim); CLI/display/caps from toml |
| tree / studio / compare orchestration | still in host — **must move to .lyn** |
| Full vendor Admin niche | open |

Rough DB surface vs archive: **~80–88%** feature-wise; **host-exit ~28%** (dump/restore + compare flow Lyn; host ~7.0k LOC).

---

## Gates

```bash
cd ~/Projects/zap
cargo run -p zap -- --check app/app.lyn
cargo run -p zap -- app/smoke_ide_db_port.lyn
LYN_TUI=dump cargo run -p zap -- app/app.lyn
```

---

## Verdict

**DB GitHub parity: partial.** Host-exit **met**; deepen engines/Admin (bar D) still open. Product stays `.lyn`.
