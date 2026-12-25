# Zap Studio 3.x (own-drawn UI, Lyn)

**SSOT for desktop Studio** — product code is `.lyn` ([Lyn #530](https://github.com/tobbikz/Lyn/issues/530), [#531](https://github.com/tobbikz/Lyn/issues/531)).
Every pixel, the window, input, clipboard and dialogs are Lyn (`std/gui` + `std/ui` over `lyn gui`): no GTK, no C, no widgets of others.

| Piece | Role |
|-------|------|
| `studio.lyn` | The app: title bar, tabs, Explorer tree, SQL editor (highlight, autocomplete), result grid / raw / history tabs, menus, dialogs, status bar |
| `zui.lyn` | Widget kit + dark/light palette (`tbtn`, `tab`, `menu`, `ac_popup`, `input`, …) |
| `tools.lyn` | What Studio asks this computer: git, search, files, recent files, plugins, agents, sessions, terminals, bookmarks, queries, migrations, keymap |
| `start.lyn` | Launcher: starts the interface host, `latticed` if it is there and not running, and `studio.lyn` |
| `jobs.lyn` | Tables (CSV, TSV) as JSON, TOML settings, CSV and DataGrip import, themes, Brain over MCP |
| `bridge.lyn` | Long-lived sessions behind a unix socket: LSP, DAP, pty terminal, headless Neovim, SSH tunnels. Transport only; product logic stays in `.lyn` |
| `dba.sql` | Engine health / admin SQL per driver (`## driver view` sections), served by `db.lyn dba_list` / `dba_sql` |
| `zcore.lyn` | Logic ported from the Rust Zap: query params, paging, destructive guard, PII mask, export, CREATE TABLE, column stats, ER layout, chart scale (see `MIGRATION.md`) |
| `ide.lyn` | What the window asks for, whatever the database, + pure helpers: statement splitter, SQL formatter, autocomplete, column order, history |
| `db.lyn` | What Studio asks about databases: run, cancel, grid, explorer, history, connections, snippets, audit log, compare, dump |
| `pg.lyn` | PostgreSQL in its own protocol: signing in, queries, files of `pg_dump` |
| `my.lyn` | MySQL and MariaDB in their own protocol: signing in, queries, files of SQL, dumps |
| `session.lyn` | One connection of PostgreSQL or MySQL that stays open, for manual transactions |
| `drive.lyn` | Connections and drivers: how each database is asked. Lattice still goes through Python, in its own repo |
| `engines.lyn` | Redis, MongoDB, ClickHouse, Elasticsearch, Trino, BigQuery and Snowflake, in their own protocols |
| `mssql.lyn` | SQL Server through `sqlcmd`, with dump and restore |
| `selftest_engines.lyn` | `engines.lyn` against small servers of its own |
| `selftest_door.lyn` | What `door.lyn` lets in, and what not |
| `table.lyn` | The structure panel of a table, per driver |
| `selftest_db.lyn` | `db.lyn` and `tools.lyn` as Studio runs them, without a database |
| `selftest_bridge.lyn` | The bridge against small servers of its own: LSP, DAP, SQL, terminal, tunnels |
| `only_lyn.lyn` | The rule: only Lyn. Lists what is still in other languages; the list may only get shorter |
| `selftest.lyn` | Pure checks (splitter, `fmt`, `suggest`, `table_of`, …) |
| `selftest_pg.lyn` | `pg.lyn` against a small PostgreSQL of its own, that also lies |
| `selftest_my.lyn` | The same for `my.lyn` |
| `lab.lyn` | Real database servers of this computer for the tests: bring, start, stop. `lab_certs.lyn` makes their certificates |
| `nums.lyn` | The numbers that are read in a text: a port, a setting, a cell. One that is no number is `None`, or what the caller says, and never a silent 0 |
| `door.lyn` | Where a text that comes from outside (a file, a program, the network, a folder that is read) becomes the path of a file, or a program that starts: each function looks at something first Also what the person writes as SQL (`their_sql`, the only place that lets it in), names in SQL (`sql_names`), and the options of `ssh` |
| `packages.lyn` | Programs of conda-forge in a folder: which ones go together, their SHA-256, and the names inside them. `stub.lyn` writes an empty library. `selftest_packages.lyn` checks both |
| `e2e.lyn` | Zap against those servers. `e2e_tls.lyn`: certificates. `e2e_kit.lyn`: what both share. `e2e_gen.lyn`: the SQL that Studio writes |
| `smoke.lyn` | The whole app without a window, over PostgreSQL and SQLite: what it says, writes and draws |

## Run

```bash
lyn --eval studio/start.lyn        # real window (needs a display)
lyn --eval studio/smoke.lyn        # headless smoke; lab.lyn up pg first
```

Keys: `Ctrl+Enter`/`Ctrl+R` run statement at caret · `Ctrl+Space` autocomplete (↑↓ Enter/Tab Esc) · `Ctrl+O` open · `Ctrl+S` save · `Ctrl+Q` quit.
**Ctrl+K** opens the command palette (type to filter, ↑↓ Enter, Esc) · the explorer slides in/out from the rail icon · toasts report copy / update / errors.
Mouse: header click cycles sort asc/desc/none · right-click grid or tree for context menu · double-click a table to browse it ·
**Run all** executes up to 4 statements into result tabs · **Format** reformats SQL · **Light/Dark** switches theme · History tab lists past queries (double-click to reload).
**Run** asks for `:name` / `$n` parameters first and confirms DROP / TRUNCATE / DELETE or UPDATE without WHERE · the pager (‹ p. N › · size) pages SELECT results · palette: Export CSV / JSON, Copy as CSV / JSON / INSERT, Mask PII · table menu: Generate CREATE TABLE · click a column header for column stats in the status bar.
**Connections** (chip or palette): saved servers / files with Test, Save, Delete, Connect · `ZAP_STUDIO_CONNS` (default `~/.config/zap-studio/connections`, mode 0600; passwords are stored there in plain text) · tabs: Result / Raw JSON / History / **Chart** / **Diagram** (right-click a schema, *Show ER diagram*) · palette: Explain query, Snippets, Save query as snippet, Import CSV as SQL, Import DataGrip connections, Export audit log.
Columns appear in the order the SELECT names them (`*` expands through `DESCRIBE`), not the engine's alphabetical JSON.

Needs Lyn with `std/proc`, `std/csv` and `std/toml` (branch `feat/hashbang` or later), `std/pack` and TLS 1.2 in `std/tls`.
Env: `LYN_ROOT` `LYN_BIN` `LAT_HOST` `LAT_PORT` `LAT_HOME` `LAT_DAEMON` `LAT_INTENT_CLIENT`.

Colours: cobalt (`#0a1426` ground, `#2f6bff` accent in dark; `#0047ab` accent in light), defined in `zui.lyn` (palette fns + `light_pairs`).
Rust parity: see `MIGRATION.md`.

## Known limits (honest status — bar: `studio-own-ui`, NOT Zap Studio 1:1, not full DataGrip)

- The Lattice engine only supports a SQL subset: UPDATE with an integer `SET` and integer `WHERE`, DELETE by integer; **Edit cell** assumes the first column is the key, text/float updates report "update failed".
- Motion: hover / press / focus fades and all slides (explorer, tab underlines, overlay fade-slide, toasts, results sweep) run in the host through animation registers, so they stay at display rate even though building a frame in Lyn takes ~30 ms; Lyn only sends a frame when a target changes. Headless snapshots snap to the end state; the timing itself is covered by `scripts/gui_anim_smoke.sh` in Lyn. Clicks during the ~200 ms of a slide use the final layout (hit regions are not offset).
- Theme (dark/light) is persisted in `ZAP_STUDIO_CFG` (default `~/.config/zap-studio/theme`).
- Fonts: the UI asks for Inter first, then Noto Sans; Inter is not installed on this machine, so Noto Sans renders (install `inter-font` for the intended look).
- Paging is client-side (Lattice has no OFFSET: [Lyn-DB #3](https://github.com/tobbikz/Lyn-DB/issues/3)). PostgreSQL, MySQL, ClickHouse, SQLite, DuckDB, Redis, MongoDB and Trino are tested against real servers (`e2e.lyn`). SQLite and DuckDB files need `sqlite3` / `duckdb` installed: they are optional, everything else works without them.
- Autocomplete suggests only names from the expanded tree; Run all caps at 4 result tabs.
- Sort/filter are client-side on the fetched rows.
- Verified headless (smoke asserts + screenshots of menu / autocomplete / history / light theme). Not yet verified in a live window on this machine.
- History lives in `ZAP_STUDIO_HIST` (default `~/.local/share/zap-studio/history`).
