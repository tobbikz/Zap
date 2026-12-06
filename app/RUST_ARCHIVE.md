# Rust Zap → Lyn (canonical path)

**Canonical Database Studio:** `app/**/*.lyn` in this repo (and the sync mirror `~/Projects/lyn/apps/zap`) + Lyn host (`sql_*` / `db_*` / `tui_*`) via **`lync`**.

Legacy Rust Studio crates: [`archive/rust-v1/`](../archive/rust-v1/). The `crates/zap` binary is **deprecated** for daily Studio (thin OS-kit launcher only).

## Status

| Item | State |
|------|--------|
| Lyn Studio daily loop | dogfood — see [DELETE_RUST_CHECKLIST.md](DELETE_RUST_CHECKLIST.md) |
| Rust `ide-app` / workspace smoke CI | **removed** — use `lync` + `LYN_TUI=dump` |
| Config path | `~/.config/zap/datasources.toml` (shared) |

## When to delete leftover Rust glue

1. Every row in DELETE_RUST_CHECKLIST **Required live** is `live` in FILEMAP.
2. `cargo test -p lyn --test zap_app` green (from Lyn tree).
3. Manual smoke: Home → Studio → Admin → table → WHERE → run → cell inspect → export.

Then archive or remove `crates/zap` if nothing else needs `ensure_os_kit` outside `lync`.

Code/SSH IDE stubs (`ide_git` / `ide_lsp` / …) were **deleted** from `app/` — out of scope for DB Studio.
