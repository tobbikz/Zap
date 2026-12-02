# Zap → Lyn file map (this repo)

- **Canonical:** `~/Projects/zap` — `app/**/*.lyn` + `crates/zap` + `../lyn/crates/zap-host`
- **Rust v1 reference:** [`archive/rust-v1/`](../archive/rust-v1/)
- **Host APIs:** `sql_*` / `db_*` / `db_tree_*` / `tui_*` only (via zap-host). No `zap_*` builtins.
- **Run:** `cargo run -p zap` · CI seed still mirrored under `lyn/apps/zap` until fully cut over
- **1:1 DoD:** [`PARITY_1TO1.md`](PARITY_1TO1.md) — dogfood ≠ done ([[goalpost-honesty]])

## Why `app/` looks busy

Not random. Each `ide_*.lyn` (+ optional `ide_*/`) mirrors one archive crate (`ide-git`, `ide-db`, …). Flat `.md` files are the migration contract (`PARITY` / `FILEMAP` / `MIGRATION_PCT` / …). Root `engines.lyn` / `keymap.lyn` are Studio facades; deep logic lives under `ide_db/`. Messy *looking* ≠ wrong layout — cleanup = collapse docs + drop the `lyn/apps/zap` mirror after cutover, not rename the crate map.

Status: **live** · **partial** · **stub** · **missing** · **oos**

| Archive (Rust) | Lyn | Status |
|----------------|-----|--------|
| `ide-app/app.rs` | `app/app.lyn` | **live** — Studio 1:1 (palette, discover, completions popup, snippets, ER, vault, oauth/brain) |
| `ide-app/main.rs` | `app/main.lyn` | compat stub → run `app/app.lyn` |
| `ide-db` core | `app/ide_db/**` + shrinking `zap-host` shim | **DoD: delete zap-host** — dump/restore Lyn; loaders `packs`+`admin_tree`; exec/tree still host |
| `ide-db/engines.rs` | `app/ide_db/engines.lyn` + `app/engines.lyn` (host IO) | **live** |
| `ide-db/alt_engines` | `app/ide_db/alt_engines.lyn` | **oos** deep session · ping/`cli_run` live |
| `ide-db/http_engines` | `app/ide_db/http_engines.lyn` | **oos** deep session · `http_get` ping live |
| `ide-db/query_paging` | `app/ide_db/query_paging.lyn` (+ `strutil.lyn`) | **live** · pure Lyn |
| `ide-db/query_params` | `app/ide_db/query_params.lyn` | **live** · pure Lyn |
| `ide-db/explain_format` | `app/ide_db/explain_format.lyn` | **live** · pure Lyn |
| `ide-db/result_chart` | `app/ide_db/result_chart.lyn` + `draw_glyphs.lyn` | **live** · pure Lyn |
| `ide-db/schema_cache` | `app/ide_db/schema_cache.lyn` | **live** · pure Lyn + host `db_schema_list` / `db_table_list` / `db_columns_blob` |
| `ide-db/secrets` | `app/ide_db/secrets.lyn` | **live** · pure Lyn (vault blob / TOML face) |
| `ide-db/cli_tools` | `app/ide_db/cli_tools.lyn` | **live** · pure Lyn + host `which_tool` / multi-driver dump·restore spawn |
| `ide-db/snippets` | `app/ide_db/snippets.lyn` | **live** · pure Lyn catalog |
| `ide-db/persona` | `app/ide_db/persona.lyn` | **live** · pure Lyn |
| `ide-db/oauth` | `app/ide_db/oauth.lyn` | **live** · pure Lyn |
| `ide-db/er_canvas` | `app/ide_db/er_canvas.lyn` | **live** · pure Lyn |
| `ide-db/datagrip` | `app/ide_db/datagrip.lyn` | **live** · pure Lyn (discover→host) |
| `ide-db/brain_ask` | `app/ide_db/brain_ask.lyn` | **live** helpers · ask→host |
| `ide-db/lib` | `app/ide_db/lib.lyn` | live facade (I/O in zap-host) |
| `ide-ui/keymap` | `app/keymap.lyn` | live |
| `ide-ui` render | Lyn TUI kit + `widgets.lyn` | live |
| `ide-ui/theme` | `app/theme.lyn` | live |
| `ide-core` | `app/ide_core.lyn` | live |
| `ide-fs/git/search/nvim/sessions/…` | `app/ide_*.lyn` | **OOS** for DB DoD (Code/SSH) — thin stubs OK; do not deepen |
| smoke IDE | `app/smoke_ide_crates.lyn` | live |

## Next ports (pressure order)

1. ~~Explain / paging / params~~ (pure Lyn)
2. ~~`result_chart` + `draw_glyphs`~~ (pure Lyn)
3. ~~`schema_cache` / `secrets`~~ (pure Lyn)
4. ~~`engines` / `alt_engines` / `http_engines`~~ (pure Lyn helpers)
5. ~~`cli_tools` / dump-restore helpers~~ (pure Lyn argv/resolve)
6. ~~`snippets` / `persona` / `oauth` / `er_canvas` / `datagrip` / `brain_ask`~~
7. ~~Host wiring + Studio 100%~~ (keys, palette modes, completions, ER, vault, dump/schema)

Smoke: `cargo run -p zap -- app/smoke_ide_db_port.lyn` · Studio: `LYN_TUI=dump cargo run -p zap`

## Live studio capabilities

- Explorer → Admin → DBs · type filter (`F`) · discover (`Space`)
- Results · WHERE/ORDER · paging · density · pin (`p`) · CSV/`X` SQL · chart · actions (`a`)
- Console · Tab completions · `;` snippets · schemas/tables/dump/restore
- Palette modes (Tab): commands · results · snippets · ER · oauth/brain/vault
- Conn form write-back · F5/explain/txn · scripted dump session
