# Rust Zap → Lyn (canonical path)

**Canonical Database Studio:** this directory (`lyn/apps/zap`) + Lyn host (`sql_*` / `db_*` / `tui_*`).

Legacy Rust workspace: `/home/iks/Projects/zap` (and `zap-worktrees`).

## Status

| Item | State |
|------|--------|
| Lyn Studio daily loop | dogfood — see [DELETE_RUST_CHECKLIST.md](DELETE_RUST_CHECKLIST.md) |
| Rust `ide-app` binary | **deprecated** for Studio; keep only as reference until checklist is fully `live` |
| Config path | still `~/.config/zap/datasources.toml` (shared) |

## When to delete Rust

1. Every row in DELETE_RUST_CHECKLIST **Required live** is `live` in FILEMAP.
2. `cargo test -p lyn --test zap_app` green.
3. Manual smoke: Home → Studio → Admin modal → table → WHERE → F5 → cell inspect → export.

Then:

```bash
# optional backup
mv ~/Projects/zap ~/Projects/zap-rust-archive-$(date +%Y%m%d)
# or remove worktrees first, then the tree
```

Do **not** delete until the checklist gate passes — IDE crates (`lsp`/`git`/…) are intentionally not ported.
