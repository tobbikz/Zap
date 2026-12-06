# Zap → Lyn migration % (honest)

Two bars — do not mix them.

## A) Daily-loop delete gate (PG Studio)

Checklist: [DELETE_RUST_CHECKLIST.md](DELETE_RUST_CHECKLIST.md) required rows.

| Metric | Value |
|--------|-------|
| Required rows live | **14 / 14** |
| **Daily-loop %** | **~100%** for Postgres dogfood |

Enough to archive Rust Zap for the DBA daily path (manual smoke still recommended).

## B) “Complete Zap” (all Rust product surface)

Includes FILEMAP stubs (git/lsp/dap/nvim/agents/…), remaining engines (mssql/ch/redis/…), schema-diff/charts, full mysql/sqlite Admin parity with Rust Zap.

| Bucket | Estimate |
|--------|----------|
| Studio daily (A) | done |
| mysql/sqlite Explorer+Admin slim | **in progress / partial** (~half of deferred SQL trees) |
| Other SQL/NoSQL engines | mostly missing |
| Full IDE crates | intentionally stub / out of delete gate |

**Complete-Zap % (rough):** **~40–50%** of the old Rust workspace surface (Admin mysql/sqlite deepened this pass).  
**Studio-dogfood % (what we optimize for):** **~90–95%** (PG strong; mysql/sqlite exec+catalog+deeper Admin).

## Host-exit slice (zap-host (removed) Rust → Lyn)

| Slice | Status |
|-------|--------|
| `compare.rs` | **gone** |
| Schema/data-compare **engine body** | **Lyn** `ide_db/compare.lyn` + `compare_sql/*.sql` |
| `admin_tree.rs` / `studio.rs` / `dispatch.rs` / `tree.rs` | **gone as files** — folded into parked kits |
| CSV export | **Lyn** `engines.export_csv` |
| Cell-edit / history / filter / expand / fill_root | **Lyn** |
| History / bookmarks / inspect / density / yank | **Lyn** |

### zap-host (removed) LOC (honesty)

**Active Zap product surface in Rust: 0.** Product logic lives in `apps/zap/*.lyn`.

Remaining Rust is **honest OS primitives** only (`lyn::process_cli` → `cli_run_env` / `env_get` / `read_file_soft` / `ensure_dir`), auto-registered via `ensure_os_kit` — not Zap-named kits hiding product logic. Lyn modules: `conn.lyn` (dict SSOT), `osutil.lyn` (paths/cache), `sql_on`/`packs`/`datasources` call those names directly.

| Layer | Where | Role |
|-------|-------|------|
| OS kit | `crates/lyn/src/process_cli.rs` | spawn CLI, env, soft read, mkdir |
| Conn / paths | `apps/zap/{conn,osutil}.lyn` | Lyn SSOT — no `db_conn_prop` / `cache_file` host aliases |
| Product | `apps/zap/*.lyn` | Studio / SQL / packs / datasources |

Bar `host-exit` for **product kits**: **MET** (no zap-host; no zap_thin aliases). Language still needs real OS — that Rust stays visible as OS, not as Zap.

## What still moves the needle

1. Deeper mysql/sqlite Admin / more engines only if dogfood needs them  
2. Do **not** count IDE stubs toward Studio %
