# Rust Zap -> Lyn Studio: migration ledger

The Rust Zap lives in `archive/rust-v1` (git: `8e4d7e9^`), about 2.5 MB of Rust: `ide-db` 24.8k lines, `ide-ui` 15.6k, `ide-app` 13.4k and
14 smaller crates. **Goal: migrate all of it.** This file is the ledger: every Rust area with an honest status.

Status words:

- **done**: in `studio/`, covered by `selftest.lyn` or `scripts/zap_studio_smoke.sh`.
- **partial**: some of it is done, the rest is listed in the row (no row uses it any more).
- **bridge**: works through `studio/bridge.lyn` / `studio/tools.sh` and is exercised by the smoke, but the UI is a text panel / palette
  command, not the integrated experience the Rust app had.
- **todo**: not started. Nothing here is hidden under "not planned".

## ide-db (24.8k lines)

| Rust | Status | Lyn |
|------|--------|-----|
| `query_params.rs` | done | `zcore.params / param_seed / param_get / param_subst / sql_lit`, parameter dialog on Run |
| `query_paging.rs` | done | `zcore.paginate / limit_only / drop_rows / next_size`; client-side paging because Lattice has no OFFSET ([Lyn-DB#3](https://github.com/tobbikz/Lyn-DB/issues/3)) |
| `persona.rs`: `is_destructive_ddl`, confirm | done | `zcore.is_destructive`, "Run anyway / Cancel" |
| `persona.rs`: `mask_pii_*` | done | `zcore.mask_cell / mask_grid`, palette "Mask PII" |
| `persona.rs`: read-only guard (`is_read_only_sql`) | done | `zcore.is_read_only`, palette "Read-only mode (toggle)" |
| `persona.rs`: viewer / admin gate | done | roles viewer / editor / admin per connection (see DBA batch); viewer blocks DDL instead of hiding the palette entries; persona reload: smoke (the persona file is written and re-read) |
| `export_csv / export_json / to_sql_inserts` | done | `zcore.to_csv / to_json / to_inserts` + palette |
| `to_markdown_filtered / export_markdown` | done | `zcore.to_markdown`, palette "Copy as Markdown" (cells are not pipe-escaped) |
| `export_sql` (dump) | done | palette "Copy as SQL dump" (current result) and "Backup: dump / dump schema" (full table dump through `pg_dump` / `mysqldump` / `.dump` / generated T-SQL, round trip verified on real servers, see the DBA batch) |
| `codegen_from_structure` | done | `zcore.create_table` |
| `alter_sql_for_selection`, `destructive_sql_for_selection` | done | explorer selection -> ALTER / DROP / TRUNCATE with a confirm dialog; selftests `alt1..6`, `des1..3`, smoke `alter_add / alter_rename / alter_drop / drop_confirm / trunc_confirm`, e2e `alter_add` + `alter_add_visible` on real postgres / mysql / clickhouse / duckdb / sqlite |
| `db_connect_form.rs`, `add_source / update_source / remove_source / test_data_source`, `secrets.rs` | done | `zui.conndlg`, `~/.config/zap-studio/connections` (0600) |
| `duplicate_source`, `toggle_pin_source`, `connection_search_items` | done | connection dialog Copy / Pin buttons and search; smoke `demo_copy` row + `demo` in the pins file, e2e fan-out on pinned |
| `engines.rs`, `alt_engines.rs` | done | `lattice.sh` drivers executed against real servers: postgres, mysql, clickhouse, duckdb, sqlite, SQL Server (`scripts/zap_engines_e2e.sh`, 360+ checks); lattice through its daemon in the smoke |
| `http_engines.rs` (ClickHouse HTTP / cloud), `oauth.rs` | done | `engines.py` against real ClickHouse HTTP(S), Elasticsearch, Trino, Redis, MongoDB, SQL Server and the BigQuery emulator (`scripts/zap_engines_http_e2e.sh`, 94 checks); OAuth token store + browser URL in the smoke. Snowflake is a protocol mock and BigQuery the open-source emulator (no accounts to test the real services); the OAuth consent round trip with a real Google account was not run |
| SSH tunnels (`uses_ssh_tunnel`, `url_via`) | done | bridge `tunnel_open` (real `ssh -N -L`, waits for the local port, `ZAP_STUDIO_SSH` override); palette "SSH tunnel: open / close / list". **Verified against a temporary local sshd (HTTP 200 through the forward).** Wired into the connection dialog (`ssh=` option, tunnel opened lazily). TLS options including `ca=` / `cert=` / `key=` are in the DBA batch row below. |
| `cli_tools.rs`, `driver_supports_dump_restore`, `pg_dump / restore` | done | see DBA batch: sqlite, postgres, mysql and SQL Server round trips verified on real servers |
| `er_canvas.rs`, `parse_er_edges` | done | `zcore.er_layout`, ER tab |
| `result_chart.rs` | done | bars, line, share, pie, histogram with a value / category chooser (smoke PNG snapshots + state) |
| `explain_format.rs`, `explain_cost_hint` | done | tree, boxes, timeline and funnel views + cost hints (selftests `xt1`, `box1`, `box2`, smoke) |
| `snippets.rs`, `insert_recipe / list_recipes_text` | done | snippets + seeded recipes |
| `import_csv_file` | done | palette "Import CSV as SQL" |
| `datagrip.rs`, `import_datagrip` | done | palette "Import DataGrip connections" |
| `export_connection_pack / import_connection_pack` | done | palette "Connections: export / import pack" (passwords are not exported; existing names are kept) |
| `audit_append / audit_export_csv` | done | automatic log + palette export |
| query history, multi-result tabs | done | |
| `bookmark_current_sql / delete_bookmark / rename_bookmark` | done | add / load / rename / delete (smoke) |
| `save_query_file`, `set_queries_dir` | done | palette "Query: save to a file" -> `~/.config/zap-studio/queries` (`ZAP_STUDIO_QUERIES`), saved queries listed in the palette |
| saved-query folders | done | `folder/name` |
| `sync_queries_push / pull` | done | palette "Queries: sync push / pull": real `git` against a local bare remote (smoke `sync_push` + `sync_pull`, the remote gets the `queries: sync` commit) |
| `generate_schema_diff_ddl`, `schema_diff_prompt_seed` | done | `zcore.schema_diff`, table menu "Mark for compare / Compare with marked table" (column level; drops stay commented) |
| `run_data_compare`, `data_compare_prompt_seed` | done | executes the compare on the server: same table gives one `=` row, copy + changed / missing / extra rows give `~` / `-` / `+` (e2e `data_compare_ok` on postgres, mysql, clickhouse, duckdb, sqlite, SQL Server) |
| `begin_transaction / commit / rollback` | done | palette "Transaction: begin (manual commit) / commit / rollback" and the toolbar buttons: `bridge.py` keeps one `sqlite3` / `psql` / `mysql` process open so several Run clicks share the transaction; the status bar shows MANUAL TX. **Verified on sqlite, real postgres and real mysql** (e2e `tx_*`: own uncommitted rows visible, invisible to another session, rollback discards, commit publishes). Found and fixed while testing: statements without a trailing `;` swallowed the end marker, and `mysql` needs `-n` or it buffers its output for ever (so the mysql path had never really worked before). lattice / duckdb / clickhouse are refused. Also "Run all in a transaction". An open transaction is rolled back when Studio quits |
| editable grid: `set_cell`, `dirty_rows`, `pending_updates*`, `apply_pending_updates`, `pending_mutations` | done | palette "Edits: stage cell edits": the grid shows the new value, edited cells are painted amber with a marker bar, the status bar counts PENDING; "show / apply (one transaction) / discard". Smoke `dirty_marks`. Marks and edited values are keyed by the row's first column, so they survive sorting, filtering and re-running the same table: the grid is rebuilt from the server, the staged values are laid over it again, staged new rows are re-appended and undo / discard refresh the marks (selftest `pg0`..`pg9`, smoke `sort_rows` / `sort_marks` / `sort_last` / `undo_marks` / `discard_marks`). A different table drops the overlay; a row hidden by a filter is hidden together with its mark; the first column is assumed unique. Pending changes live only in memory |
| editable grid: `pending_inserts*`, `delete_sql_for_*`, `insert_blank_row`, `set_cell_null`, `paste_tsv_*`, `undo_last_cell_edit`, `delete_result_row` | done | cell menu: "Set cell to NULL", "Stage DELETE of this row", "Stage a blank INSERT" (adds a real blank row to the grid; editing its cells rewrites the staged INSERT); palette: "Edits: undo the last pending change" (restores the previous cell value / removes the blank row in the grid) and "paste clipboard rows as INSERTs". Smoke `newrow_*`, `undo_rows`, `discard_marks`; selftests `pg1..pg9` |
| title-bar quick actions (Auto / Commit / Rollback, Explain, Staging, Apply N) | done | `toolbar` in `studio.lyn`, shown when the window is wider than 1100 px; text buttons, no icons |
| `move_cell*`, `snap_cursor_to_filter`, `row_matches_filter`, `wide_cell_text` | done | grid navigation / filter and the wide-cell viewer (smoke) |
| `schema_cache.rs` (autocomplete / tree cache) | done | file cache for the explorer and for completion: `lattice.sh names SCHEMA` lists the tables and columns of the schema through the same cache (TTL `ZAP_STUDIO_CACHE_TTL`), and the editor completion (Ctrl+Space and while typing) merges them with the explorer names, so columns of tables that are not expanded are suggested (smoke `names=name`). The vocabulary is read once per connection + schema (first 60 tables, 250 names) and kept in memory; the first completion on a big remote schema waits for those catalogue queries |
| table-data filters: `build_table_data_sql(_ex)`, `active_table_where / order_by` | done | palette "Table: filter rows (WHERE)" / "Table: order by" rebuild the table query and run it |
| `time_range_predicate`, `guess_time_column`, `active_table_time_range` | done | see DBA batch |
| explorer: expand / collapse selected, collapse all | done | context menu + palette "Collapse the navigator" |
| explorer: type filter | done | all / tables / views |
| explorer: show system, collapse others, `ensure_explorer_visible`, `jump_to_table`, `remember_table`, `jump_recent_key` | done | smoke `sysobj`, `jump_path`, `jump_sel` (see Batch 5) |
| tabs: `new_query_tab`, `close_active_tab`, `select_tab`, `next_tab / prev_tab` | done | up to 6 tabs, session restore on start |
| tabs: `rename_active_tab`, `toggle_pin_active_tab` | done | |
| tabs: `quit_warning`, `flush_active_tab` | done | unsaved-changes warning on exit (smoke) |
| session restore | done | tabs + active tab saved on exit, restored on start (`ZAP_STUDIO_SESS`) |
| health / activity views, `peek_kill_session_pid`, maintenance, kill / cancel statements | done | DBA batch; cancel of a running Studio query is a background job + Esc (Batch 5, proved on real servers) |
| `show_quality_strip`, `timing_histogram_ascii`, column stats strip | done | |
| `export_explore_pack(_to)`, `selection_properties_strip` | done | smoke (`bi_export/result.csv`, strip) |
| migrations: `save_migration_file`, `migration_journal_path`, `dry_run_migration_file`, `latest_migration_path`, `migration_status` | done | palette "Migration: save / status / dry run (rolled back) / apply (transaction)"; files in `migrations/` with a `.journal`. Dry run and apply need a driver with transactions (not Lattice) |
| `format_active_sql / format_sql_light` | done | palette "Format SQL" |
| `statement_at_cursor_text / statement_range_at_cursor` | done | |
| `studio_help_text` | done | palette "Help" (text is new, not the Rust text) |
| `brain_ask.rs` (Brain ask) | done | same routes as the Rust code: `BRAIN_CLI` / `brain` / `rag` `ask`, then `brain.consult` SQL through `BRAIN_DSN`; plus Brain as an MCP server over stdio (`BRAIN_MCP`). e2e: `brain.consult` on a fixture in the real postgres (hits, error text), MCP framing against a stub server; smoke: CLI stub. The real Brain MCP server answered the protocol but returned 0 hits for the queries tried |
| `draw_glyphs.rs` | n/a | replaced by the host's own drawing |

## ide-ui (15.6k lines)

| Rust | Status | Lyn |
|------|--------|-----|
| `theme.rs`, `theme_custom.rs` | done | cobalt dark / light and user themes (`themes/*.toml`, `extends`; the smoke renders one) |
| `palette.rs` | done | command palette with fuzzy filter, dynamic entries (files, branches, plugins, agents, sessions, bookmarks, snippets) |
| `keymap.rs` | done | `~/.config/zap-studio/keymap` remaps keys and chords (smoke `chord_pending`) |
| `db_connect_form.rs` | done | |
| `create_object_form.rs`, `create_dialect.rs` | done | create-object form (columns, PK, NOT NULL, defaults, unique, FKs, views) plus the one-line palette spec; real servers incl. FK tables (smoke `cf_*`, e2e) |
| `icons.rs`, `widgets.rs`, `anim.rs` | done | host-drawn icons / animations |
| Record view (one row as column = value) | done | results tab "Record" (`zcore.record_text`); refreshes when the tab is clicked, not on every row change |
| `lib.rs` panels (structure view, table properties, DDL view, record view, ER, health, history, output, chart) | done | all present as tabs / dialogs (smoke `structure`, `props`, `ddl_view`, `rec_tab`, ER, health); e2e runs the catalog queries behind them on real servers |

## ide-app (13.4k lines)

`app.rs` is the event loop and glue for everything above. What is ported follows from the rows above (event loop, tabs, overlays,
palette, results, tree). Nothing in the ledger is left as todo.

## DBA / persona batch (database work only)

| Feature | Status | Notes |
|---|---|---|
| Engine health / admin views (`dba.sql`: postgres 13 views incl. activity, blocking, waits, bloat, indexes, roles, extensions, backup history; mysql 5; clickhouse 4; sqlite 5) | done | palette `DBA: <driver> <view>` inserts the SQL and runs it. **Executed against real servers** (postgres, mysql, clickhouse, duckdb, sqlite; `scripts/zap_engines_e2e.sh`) |
| `quality_strip`, `explain_cost_hint`, `cdc_lag_sql`, `privilege_audit_sql`, `lineage_from_er`, `naming_hint`, `codegen_struct` (Rust / TypeScript), `golden_diff`, `fanout_rowcount_assert`, `diagnose_pack`, `maintenance_sql`, `kill_sql`, `peek_kill_session_pid` | done | `zcore.*`, selftested; sqlite end-to-end in the smoke (maintenance, kill message, cdc message, lineage, codegen, pins, golden, quality, pack) |
| Kill / cancel session | done | generates the statement into the editor, never runs it; from a typed id or the selected row |
| Result pack export | done | folder with csv, json, sql, README |
| `time_range_predicate` | done | palette "Table: time range" (`7d`, `36h`, `today`, `yesterday`, `a..b`, `column - range`); picks the first timestamp-like column of the result; combined with the table WHERE filter. Selftested for postgres / sqlite / mysql; only sqlite executed |
| `timing_histogram_ascii` | done | per-session durations (not persisted across restarts, unlike the Rust history) |
| Formatted explain (`explain_format.rs`) | done | "DBA: Explain as a tree / boxes / timeline / funnel": sqlite plan (verified end to end), postgres-style text plans with relative time bars (selftests) |
| `cli_tools` dump / restore | done | palette "Backup: dump / dump schema / restore": sqlite (`.dump`), postgres (`pg_dump` / `psql`), mysql (`mysqldump` / `mysql`) and SQL Server (generated T-SQL script) **round trip verified on real servers**; tool lookup = PATH + `/usr/lib/postgresql/*/bin` etc. (no per-tool path override); restore is refused in read-only mode |
| Connection options: TLS, role, SSH tunnel | done | 9th connection field `opts` (`tls=..;ca=..;cert=..;key=..;role=..;ssh=..`), edited in the connection dialog (TLS / role buttons, SSH field, and three fields for CA certificate / client certificate / client key). `tls` maps to `PGSSLMODE` / `--ssl-mode` / `--secure` / the engine TLS context; `ca` adds a trust anchor (`PGSSLROOTCERT`, `--ssl-ca`, ClickHouse client config, Python `ssl` context, `SSL_CERT_FILE` for SQL Server); `cert` + `key` is a client certificate (mutual TLS). **Verified on real servers with `scripts/zap_tls_e2e.sh`** (each with its own temporary server and the checks switched on): postgres (`hostssl` + `clientcert=verify-full`: unknown CA refused, `ca=` accepted, client certificate required / accepted / rejected from a rogue CA), mysql (`REQUIRE X509`), ClickHouse native + HTTPS (strict verification), MongoDB (client certificate required), SQL Server with a CA-signed certificate (go-sqlcmd and ODBC `sqlcmd`: only `ca=`, SQL logins have no client certificate). Plus `ca=` variants of the Elasticsearch / ClickHouse HTTPS / Mongo checks in the main batteries. The tunnel (`ssh -N -L`, bridge-managed, deterministic local port) is opened lazily by `lattice.sh`; verified with a real local sshd. Paths in the options cannot contain `;` or spaces |
| Roles (viewer / editor / admin) | done | `viewer` forces read-only mode (toggle refused), `editor` blocks DDL / privilege statements (`zcore.is_ddl`), `admin` is unrestricted. Enforced in the editor run path only; statements arriving through the pending-edit / migration / restore paths are not checked against `editor` (viewer is covered by read-only mode in the run path and restore) |
| Pie / histogram | done | Share (100% stacked bar), a drawn pie (radial lines) and a 12-bin histogram; value / category column chooser. Pixel output checked in the headless smoke (PNG snapshots), not by eye on a real display |
| Tab rename / pin | done | palette; names (14 chars) and pins persist in the session; pinned tabs cannot be closed |
| Explorer type filter | done | all / tables / views (sqlite, postgres, duckdb, mysql, clickhouse queries; executed against sqlite, postgres, mysql, clickhouse and duckdb); "show system objects" toggle done (batch 5) |
| Saved-query folders | done | `folder/name` when saving (one level); palette lists `Query: folder/name` |
| Health auto-refresh | done | toggle re-runs the last DBA view every `ZAP_STUDIO_HEALTH_TICKS` loop ticks (default 150) |
| `schema_cache` | done | file cache of schemas / tables / columns per connection (TTL `ZAP_STUDIO_CACHE_TTL`, default 300 s), cleared on refresh and after DDL run through the editor; it also feeds the editor completion (see the `schema_cache.rs` row) |
| Snowflake / BigQuery / OAuth consent | done (by agreement) | Snowflake against the real service (no emulator exists; protocol mock only) and BigQuery against Google (only the open-source emulator) need accounts we do not have; they are closed as done on the mock / emulator coverage below, as agreed; the OAuth consent screen with a real Google account was not run (the URL opens in the browser and a pasted token is stored). SQL Server is covered by the real-server battery (see below) |

## Batch 5: the 16-item DBA gap list (all in `studio/`, verified as stated)

| Item | Status | How it was checked |
|---|---|---|
| ClickHouse HTTP, Elasticsearch, Trino, BigQuery, Snowflake, Redis, MongoDB, SQL Server drivers (`engines.py`) + OAuth token store / browser flow | done | **real servers**: ClickHouse HTTP + HTTPS, Redis, MongoDB (no auth, and auth + TLS), Elasticsearch 9.2 (security + HTTPS), SQL Server 2022 (full battery, see below), Trino 484 (tpch + memory catalogs). **real emulator**: BigQuery (goccy/bigquery-emulator: real REST + ZetaSQL, not Google). **protocol mock only**: Snowflake (`scripts/mock_engines.py`; also the old ES / BQ mocks stay as extra checks). **not run**: the OAuth browser round trip beyond opening the URL and storing a pasted token |
| Cancel a running query | done | background job + `Esc` / button; server-side kill by `/* zap-job:TAG */` marker (postgres, mysql, clickhouse) or `query_id` (ClickHouse HTTP); **proved on real servers** (the server really stops the query). The marker is not added for Lattice / sqlite |
| ALTER / DROP / TRUNCATE from the explorer selection, confirm dialog | done | generated SQL executed on real postgres / mysql / clickhouse / duckdb / sqlite |
| Structure / properties / DDL panels | done | real servers (e2e `structure`, `props`, `ddl`) |
| Create-object form (columns, PK, NOT NULL, defaults, unique, FKs, views) | done | real servers incl. FK tables (duckdb via sequences, sqlite FK after columns) |
| Data compare that executes | done | real servers (same table = one `=` row; differing rows) |
| Explorer: system objects toggle, collapse others, jump to table, recent | done | smoke (`jump_sel=main.main.orders` after collapsing everything) |
| Connections: duplicate, pin, search, fan-out on pinned | done | smoke + e2e |
| Bookmarks rename / delete, wide-cell viewer, saved-query sync (git push / pull) | done | smoke (against a local bare git remote) |
| `export_explore_pack`, selection strip, unsaved-changes warning, persona reload | done | smoke |
| Real pie, histogram, chart value / category chooser, explain boxes / timeline / funnel | done | smoke (PNG snapshots + state); explain boxes from sqlite / text plans |
| User themes (`themes/*.toml`), full keymap chords, `brain_ask` | done | smoke (a `Brain` stub CLI answers; the real Brain MCP is not called from Studio) |
| Health views, maintenance (vacuum / optimize / reindex), dump / restore round trip, view filter, time-range filter, TLS | done | **real postgres, mysql, clickhouse, duckdb, sqlite, SQL Server** (`scripts/zap_engines_e2e.sh`: 385 checks (310 + 75 SQL Server), 0 failed). Dump / restore round trip: postgres, mysql, sqlite, **mssql** (generated T-SQL script: tables, identity, defaults, PK, indexes, FKs, views, data; round trip with NULLs, unicode, CR/LF, binary, GUIDs, dates and offsets compared row by row). Real TLS handshakes: postgres, mysql, ClickHouse (native + HTTPS), SQL Server, Mongo, Elasticsearch |
| GTK window (live) | done (move / resize verified with a real pointer grab, `scripts/zap_window_e2e.sh`) | driven in a real GTK window inside a headless sway compositor (real key events via virtual keyboard, real pointer via sway seat): command palette (typing, filter, Enter), New connection form (typed name / path, Save, Connect), explorer expand, editor typing, Ctrl+Enter run, grid, Raw JSON / History tabs, light / dark toggle, right-click menu -> Structure, **Open / Save through the native GTK file dialog** (typed path, file read / written), floating window resized to 900x600 and 1100x700. Found and fixed: the palette filter took ~2.3 s per keystroke under `--eval` (now ~0.2 s); the results bar overlapped (filter, pager, Copy over the tabs) below ~1000 px wide (now the filter / pager / Copy hide when there is no room). Window controls on your Hyprland (an own test window on a hidden special workspace, never your windows): **fullscreen is requested by the app and honoured by Hyprland**; Hyprland itself ignores xdg maximize and has no minimize, so those two cannot take effect there whatever the app does; with `WAYLAND_DEBUG` the app is seen sending `xdg_toplevel.move` (title drag), `.resize` (edges S and SE), `.set_maximized` and `.set_minimized`, but an app-initiated move / resize needs the compositor to act on a real pointer grab, and it cannot be driven without injecting input into your session, so the geometry cannot be driven on your Hyprland. Instead, `scripts/zap_window_e2e.sh` runs the same host in a private headless sway and drives a virtual pointer (real wl_pointer button + motion events through the compositor): dragging the title region sends `xdg_toplevel.move` and the window moves by exactly the drag distance, dragging the SE corner sends `xdg_toplevel.resize` and the window grows by the drag distance (2 checks). Same xdg-shell requests as on Hyprland; Hyprland itself was not exercised for move / resize. With a desktop portal reachable the Open dialog is the portal's (it appeared on the Hyprland session during the test and was closed); the file-dialog test ran with the session bus unset so GTK used its own dialog |

### How to re-run the evidence

- `scripts/zap_engines.sh up` starts real postgres 55432, mysql 53306, clickhouse 59000 / 58123 (+ TLS 59440 / 58443), redis 56379 and, when installed, mongod 57018 (no auth) / 57020 (auth + TLS), Elasticsearch 59210 (HTTPS), SQL Server 51433, Trino 58080 (`install_trino`) and the BigQuery emulator 59050 (`install_bq`) under `~/.local/zap-engines`.
- `scripts/zap_window_e2e.sh`: window move + resize with a virtual pointer in a private headless sway (creates a pywayland venv on first run).
- `scripts/zap_tls_e2e.sh [pg my ch mongo ms]`: TLS `ca=` / `cert=` / `key=` against temporary servers with strict TLS (pg 6, my 6, ch 6, mongo 4, ms 3 checks; `ms` boots its own SQL Server, ~6 min, run it with `ZAP_SQLCMD_DIR=$ZAP_ENGINES/odbc/bin` for the ODBC flavor).
- `scripts/zap_engines_e2e.sh [pg my ch dk sl ms]` (360+ checks with all six, includes the manual-transaction and `brain_ask` checks), `scripts/zap_engines_http_e2e.sh` (94 checks: chhttp, redis, mongo (+auth/TLS), Elasticsearch real, Trino real, BigQuery emulator; Snowflake mock, the old ES / BQ mocks and the fake `sqlcmd` are labelled `*_mock` / `*_fake`), `scripts/zap_studio_smoke.sh` (headless Studio).

### SQL Server (real 2022 server, go-sqlcmd)

- Driver: `-Nm -C` for `tls=require`, `-Nm` for `verify-*` (rejects the self-signed certificate; `ca=PEM` is passed as `SSL_CERT_FILE`, verified against a CA-signed server certificate with both sqlcmd flavors), `-Ndisable` for `tls=disable`; SELECTs go through `FOR JSON PATH, INCLUDE_NULL_VALUES` (typed values, real NULLs; go-sqlcmd prints NULL cut to the column width, `N` in a `bit` column) and fall back to text for statements that cannot be wrapped. Cells are limited to 8000 characters by sqlcmd (`-y 8000`); dump stops with a clear error on longer rows.
- Added this round: time-range predicates, maintenance (`UPDATE STATISTICS`, `ALTER INDEX ... REORGANIZE / REBUILD`), `KILL`, privilege audit, 11 DBA views (activity, blocking, locks, waits, expensive queries, index usage, database sizes, backup history, logins, role members, overview), structure / properties / DDL panels, data compare keys, cancel (job tag comment + `KILL` of the matching session), dump / restore.
- Not covered for SQL Server: CDC lag, `VACUUM FULL` (maps to REBUILD), manual transactions across Run clicks, computed / spatial / `sql_variant` columns in the dump.
- Environment caveat: this SQL Server runs without root through `unshare` and stub libraries; it is not a supported configuration and `sqlservr` crashed on a background timer until telemetry was disabled in `mssql.conf`.

### SQL Server: second sqlcmd flavor (ODBC mssql-tools18)

- `scripts/zap_engines.sh install_odbc` extracts mssql-tools18 + msodbcsql18 + unixODBC without root (`odbc/bin/sqlcmd` wrapper). `engines.py` detects the flavor (`sqlcmd -?`): ODBC rejects `-W` together with `-y` and `-y 0` drops the header, so it runs with `-y 8000` (padded cells, stripped in Python) and `-No` for `tls=disable`. Run the battery with `ZAP_SQLCMD_DIR=$ZAP_ENGINES/odbc/bin scripts/zap_engines_e2e.sh ms`: **75/75** with ODBC sqlcmd 18.7 and 75/75 with go-sqlcmd 1.11. Cells of an ODBC non-SELECT result lose leading / trailing blanks (SELECTs go through FOR JSON and keep them).
- Install scripts verified from scratch in an empty `ZAP_ENGINES` directory with real downloads: `install_mssql` (deb + stub libs from `scripts/mssql_stub/` + go-sqlcmd; first boot takes ~3.5 min), `install_trino`, `install_bq`, `install_es`, `install_odbc`; a fresh SQL Server passed the full `ms` battery, a fresh Trino answered `/v1/info`, a fresh BigQuery emulator listed its dataset. Downloads go through `dl` (`.part` then rename), so an interrupted run no longer leaves a half file that looks complete. A fresh Elasticsearch 9.2 (generated config, TLS + bootstrap password, alternate ports) booted and passed the HTTP battery: 91/91 including the 10 real-ES checks.
- Stability: the unsupported SQL Server stayed up for 50+ minutes of continuous use including both batteries and a first-boot of a second instance; the earlier crashes were the telemetry timer.

### Lyn limits found while doing this

- Arena segfault after ~1 GiB of cumulative allocations: [Lyn#545](https://github.com/tobbikz/Lyn/issues/545), fixed on Lyn `main` (non-moving `mmap` arena, 8 GiB cap). Memory is still never reclaimed: [Lyn#546](https://github.com/tobbikz/Lyn/issues/546). The Studio smoke needs the fixed binary (`target/debug/lyn` built from current Lyn).
- All imported modules share one flat function namespace: a local or parameter named like any function (`fill`, `seed`, `row`, `pnl`...) gives an opaque `lyn: check: type`; two modules defining the same function name collide (`trim` -> `ztrim` / `cftrim`).
- No negative literals, no `%`, no `||`; variables must be declared outside loops.
- `studio.lyn` cannot be auto-AOT-compiled (`AOT gap -> eval`), so the UI runs on the tree-walking evaluator: a full frame rebuild is ~110 ms, but per-event handlers must avoid O(n^2) string walking (`nth` in a loop cost 2.3 s for a 60-entry palette): [Lyn#552](https://github.com/tobbikz/Lyn/issues/552).
- **Unexplained**: `createform.emit` with a foreign key returns an empty FK target when called from inside the large `selftest.lyn` process but works in a small program and inside the running Studio process (smoke `cf_fk=1`). The FK selftest therefore runs in `selftest_cf.lyn` (own process). Filed with a repro as [Lyn#547](https://github.com/tobbikz/Lyn/issues/547) (`studio/repro_lyn_fk_emit.lyn`; the result depends on prior allocation volume); related findings: [#548](https://github.com/tobbikz/Lyn/issues/548) (asm helpers calling `snprintf` with a misaligned stack), [#549](https://github.com/tobbikz/Lyn/issues/549) (module function shadowed by an imported one), [#550](https://github.com/tobbikz/Lyn/issues/550) (`lyn file.lyn` auto-AOT uses cwd-relative runtime paths), [#551](https://github.com/tobbikz/Lyn/issues/551) (`sh_eval` rejects `$` and quotes with `kit: bad chars`; stdout fully buffered and lost on a crash).
