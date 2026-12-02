# Zap Lyn — parity contract (Definition of Done)

**Ultimate DoD:** Database IDE in **pure `.lyn`** with parity to [`github.com/tobbikz/zap`](https://github.com/tobbikz/zap) DB product — then **delete `zap-host`**.  
Local mirror: [`archive/rust-v1/`](../archive/rust-v1/). Live: `app/**/*.lyn` (+ thin Lyn runtime kits only).

Bare **100% / terminado** → DB product works **without** `crates/zap-host` product logic.  
[[goalpost-honesty]]

---

## Architecture (human-signed 2026-12-01)

| Layer | Allowed | Forbidden |
|-------|---------|-----------|
| Zap product (Admin, Studio rules, engines, Explorer, compare, UI flow) | **`.lyn` only** | New logic in `zap-host` |
| Language runtime (TUI paint, `cli_run`/`which`, fs) | **Lyn generic kits** | A Zap-specific Rust product crate |
| `zap-host` | **Temporary shim** while porting; shrink → **delete** | Growing Admin/tree/studio/compare in Rust |

**OOS (do not migrate):** Neovim/Code, SSH/RDP sessions, term/agents/lsp/dap.

### Exit `zap-host` (ordered)

1. **Admin SQL packs** → `app/ide_db/admin_sql/*.sql` + `admin_sql.lyn` (**started**)
2. Explorer Admin / tree expand → `.lyn`
3. schema-diff / data-compare → `.lyn`
4. Studio bridge (`sql_*` / `db_*`) → `.lyn` + Lyn kits
5. Delete `zap-host`; `crates/zap` only registers Lyn kits + runs `app/`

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
| **A · Dogfood** | Daily PG Studio | **met** (still via shim host) |
| **B · Studio 1:1** | Studio/DB shell vs archive | **met** (shim) |
| **D · Engines / Admin** | Drivers + Admin depth | **in progress** |
| **E · Host exit** | Product = `.lyn`; `zap-host` gone | **not met** (packs moved to files; host still loads them) |
| **DB GitHub parity** | A+B+D **and** E | **not met** |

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

**DB GitHub parity: not met.** Feature port advanced; **architecture DoD now requires eliminating `zap-host`.** Stop growing Rust product code; finish in `.lyn`.
