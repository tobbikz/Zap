# Zap → Lyn file map

- **Product SSOT:** this directory (`app/**/*.lyn`)
- **Run:** `lync --run apps/zap/main.lyn` (from Lyn) — **not** `cargo run -p zap`
- **Rust v1 reference:** [`archive/rust-v1/`](../archive/rust-v1/)
- **Architecture (mermaid):** [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md)
- **Thin launcher:** `crates/zap` is deprecated glue (`ensure_os_kit`); dogfood with **`lync`**
- **1:1 DoD:** [PARITY_1TO1.md](PARITY_1TO1.md) — dogfood ≠ full engine parity

## Folder intent

| Area | Paths | Intent |
|------|--------|--------|
| Entry | `main.lyn`, `app.lyn` | Boot + TUI loop |
| Studio core | `studio.lyn`, `tree.lyn`, `keymap.lyn`, `theme.lyn`, `conn.lyn`, `datasources.lyn`, `sql_on.lyn`, `packs.lyn`, `engines.lyn`, `result.lyn`, `admin_tree.lyn`, … | **Live** daily DB IDE |
| DB depth | `ide_db/**` | Engines, explorer SQL, charts, secrets, dump helpers |
| OOS stubs | `ide_git*`, `ide_lsp*`, `ide_nvim*`, `ide_term*`, `ide_search*`, `ide_dap*`, `ide_agents*`, … | Keep thin — Code/SSH not in DB DoD |
| Docs | `README.md`, `docs/ARCHITECTURE.md`, `FILEMAP.md`, `RUST_ARCHIVE.md`, … | Contract + diagrams |
| Probes | `_*.lyn`, `qa_*.lyn` | Local smoke — not shipped UX |

## Archive → Lyn (status)

Status: **live** · **partial** · **stub** · **missing** · **oos**

| Archive (Rust) | Lyn | Status |
|----------------|-----|--------|
| `ide-app/app.rs` | `app.lyn` | **live** — Studio loop |
| `ide-app/main.rs` | `main.lyn` | entry → `run_scripted` |
| `ide-db` core | `ide_db/**` + `studio` / `sql_on` / `packs` / `tree` | **live** (deepen engines/Admin still open) |
| `ide-ui/keymap` | `keymap.lyn` | live |
| `ide-ui` render | Lyn TUI kit | live |
| `ide-ui/theme` | `theme.lyn` | live |
| `ide-core` | `ide_core.lyn` | live |
| `ide-fs/git/search/nvim/…` | `ide_*.lyn` | **oos** stubs |

## Live studio capabilities

- Explorer → Admin → DBs · type filter · discover (`Space`)
- Results · WHERE / ORDER / `;` time · paging · density · pin · export · chart · fullscreen (`F` / `Ctrl-F`)
- Console · Tab completions · Ctrl-Enter run · txn chords · pickers (db/schema/limit/history/tabs)
- Conn form · F5/explain · dump/restore session
