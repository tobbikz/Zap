# Rust Zap -> Lyn Studio: migration ledger

The Rust Zap lives in `archive/rust-v1` (git: `8e4d7e9^`), about 2.5 MB of Rust: `ide-db` 24.8k lines, `ide-ui` 15.6k, `ide-app` 13.4k and
14 smaller crates. **Goal: migrate all of it.** This file is the ledger: every Rust area with an honest status.

Status words:

- **done**: in `studio/`, covered by `selftest.lyn` or `scripts/zap_studio_smoke.sh`.
- **partial**: some of it is done, the rest is listed in the row.
- **bridge**: works through `studio/bridge.py` / `studio/tools.sh` and is exercised by the smoke, but the UI is a text panel / palette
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
| `persona.rs`: viewer / admin gate | done | roles viewer / editor / admin per connection (see DBA batch); `reload_persona_config` todo, viewer does not hide DDL palette entries, it blocks them |
| `export_csv / export_json / to_sql_inserts` | done | `zcore.to_csv / to_json / to_inserts` + palette |
| `to_markdown_filtered / export_markdown` | done | `zcore.to_markdown`, palette "Copy as Markdown" (cells are not pipe-escaped) |
| `export_sql` (dump) | partial | palette "Copy as SQL dump": generic CREATE TABLE (numeric / text) + INSERTs of the current result; not a full-table dump |
| `codegen_from_structure` | done | `zcore.create_table` |
| `alter_sql_for_selection`, `destructive_sql_for_selection` | todo | |
| `db_connect_form.rs`, `add_source / update_source / remove_source / test_data_source`, `secrets.rs` | done | `zui.conndlg`, `~/.config/zap-studio/connections` (0600) |
| `duplicate_source`, `toggle_pin_source`, `connection_search_items` | todo | |
| `engines.rs`, `alt_engines.rs` | done / untested | `lattice.sh` drivers: sqlite **tested**; lattice **tested**; postgres / mysql / clickhouse / duckdb via their CLIs (binaries not installed here, only the converters are tested) |
| `http_engines.rs` (ClickHouse HTTP / cloud), `oauth.rs` | todo | |
| SSH tunnels (`uses_ssh_tunnel`, `url_via`) | done | bridge `tunnel_open` (real `ssh -N -L`, waits for the local port, `ZAP_STUDIO_SSH` override); palette "SSH tunnel: open / close / list". **Verified against a temporary local sshd (HTTP 200 through the forward).** Not wired into the connection dialog: you open the tunnel, then connect to `127.0.0.1:LOCALPORT`. TLS options (`tls_required`, `verifies_tls_chain`, `accepts_invalid_certs`) still todo |
| `cli_tools.rs`, `driver_supports_dump_restore`, `pg_dump / restore` | partial | see DBA batch: sqlite verified, postgres / mysql untested |
| `er_canvas.rs`, `parse_er_edges` | done | `zcore.er_layout`, ER tab |
| `result_chart.rs` | partial | bars, line, share (stacked bar); no real pie / histogram, no value / category column chooser |
| `explain_format.rs`, `explain_cost_hint` | partial | tree view + cost hints done; boxes / funnel views todo |
| `snippets.rs`, `insert_recipe / list_recipes_text` | done | snippets + seeded recipes |
| `import_csv_file` | done | palette "Import CSV as SQL" |
| `datagrip.rs`, `import_datagrip` | done | palette "Import DataGrip connections" |
| `export_connection_pack / import_connection_pack` | done | palette "Connections: export / import pack" (passwords are not exported; existing names are kept) |
| `audit_append / audit_export_csv` | done | automatic log + palette export |
| query history, multi-result tabs | done | |
| `bookmark_current_sql / delete_bookmark / rename_bookmark` | partial | add / load done (`tools.sh bm_*`); rename / delete from the UI todo |
| `save_query_file`, `set_queries_dir` | done | palette "Query: save to a file" -> `~/.config/zap-studio/queries` (`ZAP_STUDIO_QUERIES`), saved queries listed in the palette |
| saved-query folders | done | `folder/name` |
| `sync_queries_push / pull` | todo | |
| `generate_schema_diff_ddl`, `schema_diff_prompt_seed` | done | `zcore.schema_diff`, table menu "Mark for compare / Compare with marked table" (column level; drops stay commented) |
| `run_data_compare`, `data_compare_prompt_seed` | partial | `zcore.data_diff` writes EXCEPT / COUNT statements into the editor; not executed automatically |
| `begin_transaction / commit / rollback` | done / partial | palette "Transaction: begin (manual commit) / commit / rollback": `bridge.py` keeps one `sqlite3` process open, so several Run clicks share the transaction; the status bar shows MANUAL TX. **Tested on sqlite.** The postgres (`psql`) and mysql paths exist but are untested; lattice / duckdb / clickhouse are refused. Also "Run all in a transaction" for a single script. No toolbar buttons yet; an open transaction is rolled back when Studio quits |
| editable grid: `set_cell`, `dirty_rows`, `pending_updates*`, `apply_pending_updates`, `pending_mutations` | done / partial | palette "Edits: stage cell edits" keeps edited UPDATEs in a pending buffer (the grid shows the new value, the status bar counts PENDING), then "show / apply (one transaction) / discard". Dirty cells are not highlighted; pending changes live only in memory |
| editable grid: `pending_inserts*`, `delete_sql_for_*`, `insert_blank_row`, `set_cell_null`, `paste_tsv_*`, `undo_last_cell_edit`, `delete_result_row` | done / partial | cell menu: "Set cell to NULL", "Stage DELETE of this row", "Stage a blank INSERT"; palette: "Edits: undo the last pending change", "paste clipboard rows as INSERTs". Pending statements are SQL text (blank INSERT is all NULL, to be edited via show pending / UPDATE); there is no in-grid blank row, and undo does not revert the grid display |
| title-bar quick actions (Auto / Commit / Rollback, Explain, Staging, Apply N) | done | `toolbar` in `studio.lyn`, shown when the window is wider than 1100 px; text buttons, no icons |
| `move_cell*`, `snap_cursor_to_filter`, `row_matches_filter`, `wide_cell_text` | partial | grid navigation / filter done; wide-cell viewer todo |
| `schema_cache.rs` (autocomplete / tree cache) | partial | file cache for the explorer, see DBA batch; no in-memory cache for completion |
| table-data filters: `build_table_data_sql(_ex)`, `active_table_where / order_by` | done | palette "Table: filter rows (WHERE)" / "Table: order by" rebuild the table query and run it |
| `time_range_predicate`, `guess_time_column`, `active_table_time_range` | done | see DBA batch |
| explorer: expand / collapse selected, collapse all | done | context menu + palette "Collapse the navigator" |
| explorer: type filter | done | all / tables / views |
| explorer: show system, collapse others, `ensure_explorer_visible`, `jump_to_table`, `remember_table`, `jump_recent_key` | todo | |
| tabs: `new_query_tab`, `close_active_tab`, `select_tab`, `next_tab / prev_tab` | done | up to 6 tabs, session restore on start |
| tabs: `rename_active_tab`, `toggle_pin_active_tab` | done | |
| tabs: `quit_warning`, `flush_active_tab` | todo | unsaved-changes warning on exit |
| session restore | done | tabs + active tab saved on exit, restored on start (`ZAP_STUDIO_SESS`) |
| health / activity views, `peek_kill_session_pid`, maintenance, kill / cancel statements | done | DBA batch; `request_query_cancel` (cancel a running Studio query) todo: needs a bridge-managed query process |
| `show_quality_strip`, `timing_histogram_ascii`, column stats strip | done | |
| `export_explore_pack(_to)`, `selection_properties_strip` | todo | the result-pack folder export covers the data part only |
| migrations: `save_migration_file`, `migration_journal_path`, `dry_run_migration_file`, `latest_migration_path`, `migration_status` | done | palette "Migration: save / status / dry run (rolled back) / apply (transaction)"; files in `migrations/` with a `.journal`. Dry run and apply need a driver with transactions (not Lattice) |
| `format_active_sql / format_sql_light` | done | palette "Format SQL" |
| `statement_at_cursor_text / statement_range_at_cursor` | done | |
| `studio_help_text` | done | palette "Help" (text is new, not the Rust text) |
| `brain_ask.rs` (Brain MCP ask) | todo | |
| `draw_glyphs.rs` | n/a | replaced by the host's own drawing |

## ide-ui (15.6k lines)

| Rust | Status | Lyn |
|------|--------|-----|
| `theme.rs`, `theme_custom.rs` | partial | cobalt dark / light done; user theme files todo |
| `palette.rs` | done | command palette with fuzzy filter, dynamic entries (files, branches, plugins, agents, sessions, bookmarks, snippets) |
| `keymap.rs` | partial | `~/.config/zap-studio/keymap` (`key:ctrl+g=click:fmt`) remaps keys; the full default keymap table and chords todo |
| `db_connect_form.rs` | done | |
| `create_object_form.rs`, `create_dialect.rs` | partial | palette "Create object": one-line spec -> DDL for table / index / view / schema / database with per-driver type mapping (`zcore.create_obj`). No form dialog, no constraints / defaults / FKs |
| `icons.rs`, `widgets.rs`, `anim.rs` | done | host-drawn icons / animations |
| Record view (one row as column = value) | done | results tab "Record" (`zcore.record_text`); refreshes when the tab is clicked, not on every row change |
| `lib.rs` panels not covered above (structure view, table properties, DDL view, etc.) | todo | |

## ide-app (13.4k lines)

`app.rs` is the event loop and glue for everything above. What is ported follows from the rows above (event loop, tabs, overlays,
palette, results, tree). The remaining glue belongs to the **todo** rows (create-object flows, health, migrations, maintenance).

## DBA / persona batch (database work only)

| Feature | Status | Notes |
|---|---|---|
| Engine health / admin views (`dba.sql`: postgres 13 views incl. activity, blocking, waits, bloat, indexes, roles, extensions, backup history; mysql 5; clickhouse 4; sqlite 5) | done | palette `DBA: <driver> <view>` inserts the SQL and runs it. **Executed against real servers** (postgres, mysql, clickhouse, duckdb, sqlite; `scripts/zap_engines_e2e.sh`) |
| `quality_strip`, `explain_cost_hint`, `cdc_lag_sql`, `privilege_audit_sql`, `lineage_from_er`, `naming_hint`, `codegen_struct` (Rust / TypeScript), `golden_diff`, `fanout_rowcount_assert`, `diagnose_pack`, `maintenance_sql`, `kill_sql`, `peek_kill_session_pid` | done | `zcore.*`, selftested; sqlite end-to-end in the smoke (maintenance, kill message, cdc message, lineage, codegen, pins, golden, quality, pack) |
| Kill / cancel session | done | generates the statement into the editor, never runs it; from a typed id or the selected row |
| Result pack export | done | folder with csv, json, sql, README |
| `time_range_predicate` | done | palette "Table: time range" (`7d`, `36h`, `today`, `yesterday`, `a..b`, `column - range`); picks the first timestamp-like column of the result; combined with the table WHERE filter. Selftested for postgres / sqlite / mysql; only sqlite executed |
| `timing_histogram_ascii` | done | per-session durations (not persisted across restarts, unlike the Rust history) |
| Formatted explain (`explain_format.rs`) | partial | "DBA: Explain as a tree": sqlite plan tree (verified end to end) and postgres-style text plans with relative time bars (selftest only). The boxes / funnel views are not ported. Note: sqlite 3.4x prints EXPLAIN QUERY PLAN as text even with `-json`; `lattice.sh` converts it |
| `cli_tools` dump / restore | partial | palette "Backup: dump / dump schema / restore": sqlite (`.dump`, verified), postgres (`pg_dump` / `psql`) and mysql (`mysqldump` / `mysql`) **round trip verified on real servers**; mssql dump not implemented; tool lookup = PATH + `/usr/lib/postgresql/*/bin` etc., no per-tool path override; restore is refused in read-only mode |
| Connection options: TLS, role, SSH tunnel | done | 9th connection field `opts` (`tls=..;role=..;ssh=..`), editable in the connection dialog. TLS maps to `PGSSLMODE` / `--ssl-mode` / `--secure`; the tunnel (`ssh -N -L`, bridge-managed, deterministic local port) is opened lazily by `lattice.sh` before the first query / transaction / dump. **Verified with a real postgres and mysql over TLS (`require`) and a real local sshd tunnel**, plus fake `psql` / `mysql` / `ssh` for the argument shape. ClickHouse TLS is untested. `tls=verify-*` needs the CA configured on the client side; there is no CA path field |
| Roles (viewer / editor / admin) | done | `viewer` forces read-only mode (toggle refused), `editor` blocks DDL / privilege statements (`zcore.is_ddl`), `admin` is unrestricted. Enforced in the editor run path only; statements arriving through the pending-edit / migration / restore paths are not checked against `editor` (viewer is covered by read-only mode in the run path and restore) |
| Pie / histogram | done | Share (100% stacked bar), a drawn pie (radial lines) and a 12-bin histogram; value / category column chooser. Pixel output checked in the headless smoke (PNG snapshots), not by eye on a real display |
| Tab rename / pin | done | palette; names (14 chars) and pins persist in the session; pinned tabs cannot be closed |
| Explorer type filter | done | all / tables / views (sqlite, postgres, duckdb, mysql, clickhouse queries; executed against sqlite, postgres, mysql, clickhouse and duckdb); "show system objects" toggle done (batch 5) |
| Saved-query folders | done | `folder/name` when saving (one level); palette lists `Query: folder/name` |
| Health auto-refresh | done | toggle re-runs the last DBA view every `ZAP_STUDIO_HEALTH_TICKS` loop ticks (default 150) |
| `schema_cache` | partial | file cache of schemas / tables / columns per connection (TTL `ZAP_STUDIO_CACHE_TTL`, default 300 s), cleared on refresh and after DDL run through the editor. It speeds up the explorer; it is not the Rust in-memory structure used by completion |
| Still todo | todo | CA path / client certificates for TLS (needs the CA configured on the client side); Snowflake against the real service (no emulator exists; protocol mock only); BigQuery against Google (only the open-source emulator); SQL Server cancel / TLS verified with go-sqlcmd only (the ODBC `sqlcmd` flags were not run) |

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
| Health views, maintenance (vacuum / optimize / reindex), dump / restore round trip, view filter, time-range filter, TLS | done | **real postgres, mysql, clickhouse, duckdb, sqlite, SQL Server** (`scripts/zap_engines_e2e.sh`: 360 checks, 0 failed). Dump / restore round trip: postgres, mysql, sqlite, **mssql** (generated T-SQL script: tables, identity, defaults, PK, indexes, FKs, views, data; round trip with NULLs, unicode, CR/LF, binary, GUIDs, dates and offsets compared row by row). Real TLS handshakes: postgres, mysql, ClickHouse (native + HTTPS), SQL Server, Mongo, Elasticsearch |
| GTK window (live) | done / partial | driven in a real GTK window inside a headless sway compositor (real key events via virtual keyboard, real pointer via sway seat): command palette (typing, filter, Enter), New connection form (typed name / path, Save, Connect), explorer expand, editor typing, Ctrl+Enter run, grid, Raw JSON / History tabs, light / dark toggle, right-click menu -> Structure, **Open / Save through the native GTK file dialog** (typed path, file read / written), floating window resized to 900x600 and 1100x700. Found and fixed: the palette filter took ~2.3 s per keystroke under `--eval` (now ~0.2 s); the results bar overlapped (filter, pager, Copy over the tabs) below ~1000 px wide (now the filter / pager / Copy hide when there is no room). Window controls: with `WAYLAND_DEBUG` the app is seen sending `xdg_toplevel.move` (title drag), `.resize` (edges S and SE), `.set_maximized` and `.set_minimized`; sway ignores minimize / maximize and did not act on the move / resize requests produced by its emulated pointer, so the effect on geometry is **not verified** (needs a compositor that honours them, e.g. your Hyprland). With a desktop portal reachable the Open dialog is the portal's (it appeared on the Hyprland session during the test and was closed); the file-dialog test ran with the session bus unset so GTK used its own dialog |

### How to re-run the evidence

- `scripts/zap_engines.sh up` starts real postgres 55432, mysql 53306, clickhouse 59000 / 58123 (+ TLS 59440 / 58443), redis 56379 and, when installed, mongod 57018 (no auth) / 57020 (auth + TLS), Elasticsearch 59210 (HTTPS), SQL Server 51433, Trino 58080 (`install_trino`) and the BigQuery emulator 59050 (`install_bq`) under `~/.local/zap-engines`.
- `scripts/zap_engines_e2e.sh [pg my ch dk sl ms]` (360 checks with all six), `scripts/zap_engines_http_e2e.sh` (91 checks: chhttp, redis, mongo (+auth/TLS), Elasticsearch real, Trino real, BigQuery emulator; Snowflake mock, the old ES / BQ mocks and the fake `sqlcmd` are labelled `*_mock` / `*_fake`), `scripts/zap_studio_smoke.sh` (headless Studio).

### SQL Server (real 2022 server, go-sqlcmd)

- Driver: `-Nm -C` for `tls=require`, `-Nm` for `verify-*` (rejects the self-signed certificate), `-Ndisable` for `tls=disable`; SELECTs go through `FOR JSON PATH, INCLUDE_NULL_VALUES` (typed values, real NULLs; go-sqlcmd prints NULL cut to the column width, `N` in a `bit` column) and fall back to text for statements that cannot be wrapped. Cells are limited to 8000 characters by sqlcmd (`-y 8000`); dump stops with a clear error on longer rows.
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
