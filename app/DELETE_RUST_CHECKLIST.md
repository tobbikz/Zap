# Delete Rust Zap — daily-loop checklist

Barra de done: **Database Studio on Lyn** replaces `/home/iks/Projects/zap` for the DBA daily loop. Full IDE crates (`git`/`lsp`/`dap`/…) are **out of scope**.

| Area | Capability | Status |
|------|------------|--------|
| Home | Sources list + enter Studio | live |
| Explorer | Source → Admin → DBs → Schema → Tables/Views | live |
| Admin | Health / Roles / Maint → kit modal grid | live |
| Admin | vacuum / dump / grant + `pg_dump` | live |
| Structure | Columns / keys for selected table | live |
| Console | Editable buffer + F5/run + explain + txn | live |
| Results | Lyn grid, WHERE/ORDER, limit, paging, density | live |
| Results | Yank cell/row + cell inspect modal + CSV export | live |
| Results | Inline cell edit (`e`) → queue UPDATE → Apply (`u`) | live |
| Results | Insert row (`I`) / Delete row (`D`) → Apply (`u`) | live |
| Results | Undo cell/row mutation (`U`) before Apply | live |
| Config | Add/edit connection write-back to `datasources.toml` | live |
| Kit | Lyn buffer paint (no ratatui in `tui/`) | live |
| CI | `LYN_TUI=dump` scripted + eval≡vm smoke | live |

## Explicitly deferred (not blocking delete)

- mysql/sqlite Admin **vendor-depth** (slim Health live; not full Rust Zap parity)
- Remaining engines (mssql/ch/redis/…)
- Agents / Sessions / Terminal / nvim / LSP / DAP / git
- Schema compare / resize splits / charts

See [MIGRATION_PCT.md](MIGRATION_PCT.md) for % bars.

## Delete gate

All **Required** rows above are `live`. Final cutover steps: [RUST_ARCHIVE.md](RUST_ARCHIVE.md).

Manual smoke before `mv`/`rm` of `~/Projects/zap`:

1. Home → Enter Studio  
2. Admin Overview modal  
3. Open table → WHERE → F5  
4. Enter on Results → cell modal · `y` yank · `x` export  
5. `e` on Explorer → edit connection · F5 save  
