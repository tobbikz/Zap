# Changelog

## [2.0.0] — 2026-12-06

Zap Studio as a **Lyn application**: product logic in `app/**/*.lyn`, language + TUI from sibling [Lyn](https://github.com/tobbikz/lyn). See [README.md](README.md).

### Changed
- Product SSOT is this repo’s `app/` (not a forever parallel under `lyn/apps/zap`).
- Workspace version **2.0.0**.

### Added
- Studio console: caret/range selection, Ctrl-Enter run, history / DB / schema / limit / tabs / params pickers, txn chords (Ctrl-T/Y/R).
- Results: paging jump (G), export picker (X), sort (.), row mark/diff (m/M), softer hover/cell focus, `;` time-range filter, `F` / `Ctrl-F` Results fullscreen.
- Explorer / Structure: loading shell, icons, structure debounce; multi-line console cursor.

## Unreleased

### Security

- A package of conda-forge (`lab.lyn get`) cannot change a file out of its folder any more, by `..` nor by a link.
- In Windows a name that comes from outside does not leave its folder with `\` or with the letter of a disk either, and it is not `NUL`, `CON` or a name that ends in a point or a space.
- A program of a package that has the name of its folder inside is written as a new file, not over the one that is there. That also works in Windows.
- The command of a plugin, an agent or a session does not run when another user can write its file of settings, and it says so.
- The bridge looks at who is at the other end of its socket too: another user gets no answer. Its socket was only for this user already.
- A request for an SSH tunnel cannot give `ssh` an option that starts a program (`-o ProxyCommand=..`), nor a host that is an option. Who needs one has `~/.ssh/config`.
- The name of a table, a schema or a column goes into SQL with the quotes that its place asks for. Before, one with a `"`, a `]`, a `` ` `` or, in MySQL, a `\` could change the question.
- The address of the webhook is a web address on one line and without a user in it.

### Changed

- A port that is no number from 1 to 65535 is said, for all the drivers. Before, `abc` was port 0, or the usual one, and the answer was `Connection refused`.
- Hover and completion say what a place is (`LINE:COLUMN`) when the text is none. Before, they asked for line -1.
- `ZAP_JOB_WAIT`, `ZAP_STUDIO_CACHE_TTL` and `ZAP_STUDIO_HEALTH_TICKS` that are no number are said in the status bar when Studio starts, and the usual value is used. Before they were 0.
- `+5` in a grid counts as 5 in the statistics, the chart and the times. A number that does not fit is said, and a sum that does not fit does not close Studio.
- Cancelling a query whose file `pid` was cut cannot end Studio itself.
- Needs a Lyn whose `net`, `web` and `http` give a `Result` (#710). The reason of a connection that fails comes with it, and is said in the same words; `lab.lyn` says why it cannot see a page of packages.
- Data compare orders by the columns of the key in quotes, so a key whose name has a blank works.
- A name, a path or SQL that comes from outside goes through `studio/door.lyn`, and `lyn --check` refuses one that does not.
- Dumping a database or exporting connections to a folder says so. Before, the dump stayed beside it as `NAME.part` and the message said that it was done.

- The bridge (language servers, debuggers, terminals, SQL sessions, tunnels, Neovim) is `studio/bridge.lyn`; `bridge.py` is gone.
- The launcher is `studio/start.lyn`; `scripts/zap_studio.sh` is gone.
- `lattice.sh`, `structure.sh` and `tools.sh` are `studio/db.lyn`, `drive.lyn`, `table.lyn` and `tools.lyn`: no shell, `jq`, `awk` or `sed` behind the window.
- CSV and TSV values with zeros in front (`007`) stay as they are; before they were shown as `7`.

- `engines.py` is `studio/engines.lyn` and `studio/mssql.lyn`: Lyn speaks Redis, MongoDB and HTTP itself. TLS is Lyn's own (`std/tls.lyn`): TLS 1.3 and 1.2, without an outside review yet.
- PostgreSQL is asked in its own protocol by `studio/pg.lyn`: queries, manual transactions, cancelling, restoring and `brain_ask` no longer need `psql`. Encrypted by default when the server can; a server that asks for the password in the clear is refused unless the connection says `tls=disable`. Only `pg_dump` is still called, to dump.
- MySQL and MariaDB are asked in their own protocol by `studio/my.lyn`: queries, manual transactions, restoring and dumping need neither `mysql` nor `mysqldump`. A server that asks for a file of this computer (`LOAD DATA LOCAL`) never gets one, and the password never travels without encryption.
- The `clickhouse` driver no longer calls `clickhouse-client`: it goes over HTTP. A connection saved with the native port finds the HTTP one by itself.
- The tests against real databases bring their servers without `tar`, `unzip`, `ar`, `cc` or `micromamba`: `studio/packages.lyn` chooses and installs packages of conda-forge, `studio/stub.lyn` writes the libraries that SQL Server asks for.
- When the program of the window ends by itself, Studio ends too, with a message. Before, it stayed behind with a whole processor.
- A window with nothing to do waits for the next event instead of asking 30 times each second: 0.9 % of a CPU at rest, and it was 7.2 %.
- `db.lyn` and `bridge.lyn` are kept ready as one file each in our temporary folder (`studio/kept.lyn`): a call takes 2 ms and not 42. They are made again when Lyn or a file of ours is newer.
- `tls=verify-ca` checks who signed the certificate but not the name in it, as in PostgreSQL and MySQL.
- The webhook of the health check is sent by Lyn (`std/web.lyn`), not `curl`.
- No shell and no C left in this repo: the tests against real databases are `studio/lab.lyn`, `e2e.lyn`, `e2e_tls.lyn` and `smoke.lyn`. `scripts/` is gone, and with it `jq`, `openssl` and `curl` in the tests. The smoke runs over PostgreSQL, no longer over Lattice.
- Zap runs whole as machine code: Lyn has no interpreter any more, and needs neither `cc` nor libc.
- `studio/lattice.lyn` is `studio/ide.lyn`: it serves every database, not only Lattice.

### Fixed

- Two parts of the window used a variable of the function that called them (`ck`); now it is given to them.
- ClickHouse and Trino answers were cut at 2,000 and 500 rows without saying so.
- Trino could tell Zap to go on asking at another server, and Zap would have sent the password there.
- Queries, exports and other temporary files were in `/tmp` under fixed names that every user of the computer could read or take first. They are in a folder that only its owner can open.
- The password of a ClickHouse connection was in the command line of its client, where everybody can see it.
- The bridge could wait for ever when a program answered while another request was being served (6 of 80 runs of its test in parallel).
- Studio opens with the name of the active connection, not "Connect to a Lattice server".
- 100,000 rows of PostgreSQL take 0.2 s to read, before 1.8 s.

- COMMIT of a PostgreSQL transaction that had already failed said "COMMIT done", though the server had rolled everything back. It is now an error that says so.
- Zap finds its own files when it is not in `~/Projects/zap`, without `ZAP_ROOT`.
- Decimal numbers with more digits than a JSON reader keeps are shown as they are, not rounded.
- Two columns with the same name in a PostgreSQL answer are both shown; NULL and the empty text are told apart.
- Passwords of a manual transaction are no longer visible in the list of programs of the system.

- BigQuery and Snowflake: the certificate is always checked before the token is sent.
- MongoDB: the server has to prove that it knows the password too.
- Whole numbers above 2^53 are shown as the database has them (9007199254740993 was shown as 9007199254740992).
- The file of saved connections, which holds passwords, could become readable by others after deleting a connection.
- The audit log could keep the end of a password that has a quote in it.
- Saved connections were not listed until one was pinned.
- "Run in one transaction" failed when the last statement had no `;`.
- Blame showed a temporary file instead of the open one.
- A failed dump no longer replaces an earlier good one.

### Removed

- The Wayland test of the GTK window (`scripts/zap_window_e2e.sh`, `scripts/window_rig/`): that window is gone.
- `app/` (terminal version 2.x) and `desktop/` (Tauri). Both stay in the history.

### Added

- SQL completions cache columns for non-active schemas; `schema.table.` completes columns without switching the chip (#33).
- Results grid: `S` toggles client-side sort (ASC → DESC → off) on the focused column; sort indicator in header (#31).
- Results grid: `>` / `<` widen / narrow the focused column by 4 chars (#31).
- Studio mouse: click to focus panes, click explorer rows to select, wheel scrolls Explorer / Structure / Console / Results (#27).
- Console horizontal scroll for long SQL lines; cursor past visible columns scrolls with `▶` overflow marker (#26).
- SQL tab management keys (`t`/`+` new outside Results, `[`/`]` cycle, `x`/`Ctrl-W` close) shown in Discover and footer hints (#25).
- Run statement at cursor: `Alt-Enter` / `Shift-F5` runs only the `;`-delimited statement under the caret, or the selection (#20).

- Charts: `c` chart · `C` cycle kind (bar/line/pie) · `V` cycle value column · `L` cycle category column in Results (#110).
- Transaction chords in Results: `t` begin · `x` rollback · `X` commit; `+` still opens a SQL tab (#28).

### Fixed

- SQL completions: stop rewriting the footer status on every keystroke; popup is sufficient (#32).
- Schema diff: document scope as table + column name/type/null only; note indexes/FKs/constraints not compared (#124).
- MSSQL dump: prefer `mssql-scripter` over broken `sqlcmd SELECT *` grid path that produced non-restorable output (#109).
- MSSQL fallback dump: include full type specs (varchar length, decimal precision/scale), N-prefix string literals, GO batch separators (#113).
- dbt/seed/golden: `seed_fixtures` concatenates all `testdata/*.sql` in sorted order instead of silently keeping only the last file; `golden_diff` picks the newest CSV in `testdata/golden/` instead of hardcoding `latest.csv`; persona help notes dbt commands are recipes, schema diff is table+col only (#144).
- Data compare: deterministic ORDER BY (PK or col 1); don't collapse duplicate rows without PK; fix ClickHouse db.table resolution (#137).
- `generate_schema_diff_ddl`: strip `?` nullable markers from DDL types; patch left (target) side for `+` objects; dialect-valid DROP (no CASCADE on SQLite/MSSQL); nullability drift emits SET/DROP NOT NULL (#134).
- Structure pane: separate `structure_selected` from `structure_scroll`; ↑↓ moves selection with highlight; Enter acts on selected row (#29).
- FK jump from Structure auto-expands target schema if not loaded (#30).
- Postgres EXPLAIN uses plan-only `EXPLAIN (FORMAT TEXT)` instead of `EXPLAIN ANALYZE` to avoid executing DML/DDL (#38).
- Auto-paging and table-open SQL use `SELECT TOP` / `OFFSET FETCH` on MSSQL instead of illegal `LIMIT` (#37).
- Copy connection URI to clipboard from Explorer palette command (#35).
- Collapse-all (`c`) and collapse-others (`C`) actions in the database explorer tree (#34).
- Query history and bookmarks filter by active `source_id`; cross-engine entries still visible when no source is active (#45).
- ER sketch and FK introspection implemented for MSSQL (`sys.foreign_keys`) and DuckDB (`duckdb_constraints()`) (#117).
- Panic hook restores terminal raw mode and alternate screen on crash; user shell stays usable (#75).
- Windows truecolor: detect WT_SESSION / COLORTERM and enable full 24-bit palettes instead of forcing 16-color (#74).
- Agents/Sessions Windows defaults: use `powershell`/`python`/`where.exe`/`mstsc` on Windows; `which()` checks PATHEXT (#65).
- Default workspace avoids Downloads/Desktop/tmp; strip `\\?\` extended-length prefix from canonicalized paths (#87).
- Clipboard copy/paste retries on transient `OpenClipboard` failures; OSC 52 fallback for SSH/WSL (#161).
- Agents/Sessions keep current product mode (Database) instead of forcing Code; `db_agent_seed` always provides DB context when a source is connected (#90).
- BigQuery: poll `jobComplete` until done (~60 s timeout); fix `test_data_source` pool key mismatch (#157).
- Snowflake: `snowflake_configured` accepts env-only host/user; `output_format=csv`; CSV fallback; first-seen column order (#158).
- Redis/Mongo/ES: `guard_writable` allows read commands; Redis keys carry type-aware `query_sql`; `open_selected_table_tab` uses it; driver-specific studio starter (#91).
- PG ER: join FK columns via `referential_constraints` + `position_in_unique_constraint` for correct composite-FK mapping; ER source_table set to None (#98).
- `split_sql_script`: skip `--`/`/* */` comments outside strings; backslash-quote in non-MSSQL; track string/comment state for MSSQL `GO` (#120).
- Schema diff: reject SQLite cross-schema diff; ClickHouse single-part spec treated as database (#135).
- Airflow/BI/model deep-links use `open_browser` (Windows/macOS/Linux) (#61 #49).
- Results `P` cycles pinned columns (#44).
- FEATURES: honest completions/search scope; migration preview (not dry-run) (#47 #142).
- Data compare status notes `≤500 rows/side` (#123).
- Migration rollback skips journal rollbacks / `.down.sql` (no `.down.down`) (#92).
- `install.ps1` fails clearly when `PSScriptRoot` empty under `irm|iex` (#69).
- Terminal forwards Ctrl-* to the focused PTY; Studio terminal preferred (#145).
- Results meta shows query timeout; palette cycles 30s…off (#50).
- Kill session confirms foreign pids; help distinguishes Esc cancel vs K (#54).
- Home Recents lists recent tables (fallback: queries) (#55).
- Studio `?` help matches live keymap (no Code-only Super chords) (#39).
- Empty SELECT keeps column headers via PG prepare; no meta on 0-col (#43).
- MSSQL EXPLAIN streams SHOWPLAN rows and always clears SHOWPLAN_ALL (#57 #52).
- New connections default `ssl_trust_cert` off; form labels trust as insecure (#48).
- `split_statements` respects dollar-quotes and SQL comments (#51).
- `parse_select_target` handles quoted ids / subqueries; JOIN still refuses Apply (#53).
- Fullscreen follows focus or clears on Home / product / non-pane focus (#67).
- Home/Workspaces open 10th+ connections by unbounded index (#79).
- Fan-out assert queries pinned sources; tab binding restored (#88).
- Studio Terminal forwards keys before pane chords (#86).
- DB Home: Tab cycles Connections/Recents/Favorites + health badges (#78).
- Connect form scrolls to focused SSH fields (#96).
- MSSQL cells render uuid/decimal/date/bytes (not silent NULL) (#56).
- Results: `m` opens actions; `[`/`]` page; monitor is Shift-M (#80).
- Host chords skip forms; Ctrl-Shift-A/O wire Search/Outline (#95).
- Inspect Chart: ↑↓ move rows; header stays pinned (#118).
- ClickHouse strips trailing `;` and respects explicit `FORMAT` (#66).
- Query params: bare numbers, no Redis false positives, safer replace (#68).
- MSSQL grid edit gets primary keys via `sys.indexes` (#60).
- `split_sql_script` preserves SQL escaped quotes (`O''Brien`) (#97).
- ER navigate works for canvas; jump scoped to active source Table|View; Structure `… +N more` (#116).
- Structure Enter jumps FK targets (ToggleOrOpen → structure_confirm) (#93).
- Charts: anchor bars at 0, respect cursor col, Safe pie glyphs, downsample sparklines (#119).
- Chart `#row` labels keep grid indices when NULLs are skipped (#104).
- Results reserves height for inline chart; `m` → Hide chart (#105).
- Postgres ER/FK: join on `constraint_schema`; cross-schema edges keep `schema.table` (#114).
- SQLite ER: escape PRAGMA idents; resolve NULL `to` to parent PK (#107).
- ER canvas draws all schema tables, not only FK participants (#106).
- Pie chart: abs-normalize + clamp wedges (no OOM on mixed signs) (#103).
- ClickHouse dump: views are DDL-only; SQLInsert names real `` `db`.`table` `` (#101 #112).
- Create Table: AddBtn prev-field, Tab wraps, Delete guarded while typing, scroll (#149).
- Trino: nextUri Basic Auth, DELETE on early stop, `OFFSET…LIMIT` paging (#155).
- Elasticsearch: Explorer → `_search`; METHOD+body; tabular JSON arrays; unwrap `_id` (#156).
- DuckDB dates/decimals/timestamps render as ISO/decimal (not Debug) (#159).
- CSV/JSON import: driver-aware quoting + batched multi-row INSERT (#130).
- ER canvas: Unicode width + aligned box borders (#115).
- MSSQL ALTER ADD omits illegal `COLUMN`; `sp_rename` includes table (#127).
- Trino sends Console schema as `X-Trino-Schema` (#129).
- Admin Blocking resolves columns by name; scroll in card line units (#132).
- MySQL/MariaDB Health uses `information_schema` (no `performance_schema` required) (#133).
- CreateObject: mask Role passwords; ClickHouse Role fields; MSSQL Function uses Body (#150).
- WHERE/ORDER wells: Esc restores snapshot; caret stays visible; empty Tab switches wells (#152).
- CLI `--version` / `--help` exit cleanly; FEATURES docs pin **v0.6.3** (#141).
- Privilege / RLS inspect quotes schema/table as SQL literals (#122).
- Save as view qualifies with Console schema and uses `CREATE OR REPLACE` (#125).
- Elasticsearch/Trino HTTP honors SSH `local_port` and resolves vault passwords (#128).
- Settings editor: cursor navigation, Enter = newline, Ctrl-S saves (#148).
- Bookmarks: manage/delete/rename from palette; warn when FIFO-dropping past 40 (#163).

## [0.6.2] - 2026-11-19

### Added

- TUI design language port from Hop: tuile `Role` tokens, footer key chips, jackin L0 fill, opaque modal scrim, restrained busy spinner (`ZAP_ANIMATIONS=0` to disable). Multi-theme DataRig palettes stay unlocked. See repository README (TUI via Lyn).
- Inspect Chart keyboard controls: `c` cycles bar/line/pie, `[` `]` adjusts visible rows.

### Changed

- Default `dark` theme retuned to DataRig’s teal accent / quiet borders / selection tints; Studio panes, Console Run chip, active tabs, and Results cursor follow that chrome.
- Console F5 chip: filled accent when Console is focused, accent-ink when idle.
- Results: no row-index gutter; caret is a solid cell block; `where` / `order` use accent labels with brackets; cell peek shows value only.
- Inspect modal: quieter chrome, rail + value-only selection (no full-width wash).
- Charts: cleaner spark/bars; kind and depth are controllable from Inspect → Chart.

### Fixed

- AMOLED `black`/`white` restored to a pure canvas (no grey pane/toolbar wash); invert selection stays readable. DataRig surface hierarchy applies to chromatic themes only.
- Results/F5 accent fills only when the accent is chromatic — mono no longer washes to white-on-white.

## [0.6.1] - 2026-11-18

### Added

- GitHub Release binaries: `zap-linux-x86_64` and `zap-windows-x86_64.exe`. Install scripts download them and only compile from source if the asset is missing.

### Fixed

- Windows PowerShell: the console is switched to UTF-8, raster fonts are upgraded to Consolas for the session, and the UI uses Consolas glyphs (square borders, `|` caret, no Nerd Font private-use icons) so the layout stays aligned. Windows Terminal with Cascadia keeps rounded borders and block carets. A Nerd Font face, `[theme] icons = "nerd"`, or `ZAP_ICONS=nerd` restores the full icon set.

## [0.6.0] - 2026-11-15

### Changed

- **Rebrand to Zap** — display name **Zap** (capital Z), binary `zap`, config `~/.config/zap` (falls back to existing `~/.config/tui-ide`), GitHub `tobbikz/zap`.
