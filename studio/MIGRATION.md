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
| Engine health / admin views (`dba.sql`: postgres 13 views incl. activity, blocking, waits, bloat, indexes, roles, extensions, backup history; mysql 5; clickhouse 4; sqlite 5) | done | palette `DBA: <driver> <view>` inserts the SQL and runs it. **Only sqlite executed**; the postgres / mysql / clickhouse SQL is copied from the Rust constants and untested here |
| `quality_strip`, `explain_cost_hint`, `cdc_lag_sql`, `privilege_audit_sql`, `lineage_from_er`, `naming_hint`, `codegen_struct` (Rust / TypeScript), `golden_diff`, `fanout_rowcount_assert`, `diagnose_pack`, `maintenance_sql`, `kill_sql`, `peek_kill_session_pid` | done | `zcore.*`, selftested; sqlite end-to-end in the smoke (maintenance, kill message, cdc message, lineage, codegen, pins, golden, quality, pack) |
| Kill / cancel session | done | generates the statement into the editor, never runs it; from a typed id or the selected row |
| Result pack export | done | folder with csv, json, sql, README |
| `time_range_predicate` | done | palette "Table: time range" (`7d`, `36h`, `today`, `yesterday`, `a..b`, `column - range`); picks the first timestamp-like column of the result; combined with the table WHERE filter. Selftested for postgres / sqlite / mysql; only sqlite executed |
| `timing_histogram_ascii` | done | per-session durations (not persisted across restarts, unlike the Rust history) |
| Formatted explain (`explain_format.rs`) | partial | "DBA: Explain as a tree": sqlite plan tree (verified end to end) and postgres-style text plans with relative time bars (selftest only). The boxes / funnel views are not ported. Note: sqlite 3.4x prints EXPLAIN QUERY PLAN as text even with `-json`; `lattice.sh` converts it |
| `cli_tools` dump / restore | partial | palette "Backup: dump / dump schema / restore": sqlite (`.dump`, verified), postgres (`pg_dump` / `psql`) and mysql (`mysqldump` / `mysql`) **untested**; tool lookup = PATH + `/usr/lib/postgresql/*/bin` etc., no per-tool path override; restore is refused in read-only mode |
| Connection options: TLS, role, SSH tunnel | done | 9th connection field `opts` (`tls=..;role=..;ssh=..`), editable in the connection dialog. TLS maps to `PGSSLMODE` / `--ssl-mode` / `--secure`; the tunnel (`ssh -N -L`, bridge-managed, deterministic local port) is opened lazily by `lattice.sh` before the first query / transaction / dump. **Verified with fake `psql`, `mysql` and `ssh` on PATH** (arguments, env, tunnel list) and earlier with a real local sshd; no real postgres / mysql server was reached. `tls=verify-*` needs the CA configured on the client side; there is no CA path field |
| Roles (viewer / editor / admin) | done | `viewer` forces read-only mode (toggle refused), `editor` blocks DDL / privilege statements (`zcore.is_ddl`), `admin` is unrestricted. Enforced in the editor run path only; statements arriving through the pending-edit / migration / restore paths are not checked against `editor` (viewer is covered by read-only mode in the run path and restore) |
| Pie chart | partial | "Share" chart: 100% stacked bar with a legend and percentages (no real pie: the host has no arc primitive) |
| Tab rename / pin | done | palette; names (14 chars) and pins persist in the session; pinned tabs cannot be closed |
| Explorer type filter | done | all / tables / views (sqlite, postgres, duckdb, mysql, clickhouse queries; **only sqlite executed**); "show system objects" not ported |
| Saved-query folders | done | `folder/name` when saving (one level); palette lists `Query: folder/name` |
| Health auto-refresh | done | toggle re-runs the last DBA view every `ZAP_STUDIO_HEALTH_TICKS` loop ticks (default 150) |
| `schema_cache` | partial | file cache of schemas / tables / columns per connection (TTL `ZAP_STUDIO_CACHE_TTL`, default 300 s), cleared on refresh and after DDL run through the editor. It speeds up the explorer; it is not the Rust in-memory structure used by completion |
| Still todo | todo | http engines / oauth (the Rust talked to ClickHouse over HTTP; Studio uses `clickhouse-client`), explorer "show system objects", CA path / client certificates for TLS |

## IDE crates (out of scope since the user decision: database only)

| Crate | Status | Lyn |
|-------|--------|-----|
| `ide-git` | out of scope | user decision: only database work is migrated (no editor / Neovim / IDE tooling). Code that already exists stays in the repo but is not extended. palette: status / diff / log / blame / stage all / unstage all / commit / checkout branch / pull / push -> Output tab. No inline gutter blame, no per-hunk staging |
| `ide-search` | out of scope | user decision: only database work is migrated (no editor / Neovim / IDE tooling). Code that already exists stays in the repo but is not extended. "Search in project" (rg, grep fallback) -> Output tab. Results are text, not clickable |
| `ide-fs` | out of scope | user decision: only database work is migrated (no editor / Neovim / IDE tooling). Code that already exists stays in the repo but is not extended. file list (`git ls-files` / rg), recent files, open into editor, save. No tree view of the filesystem |
| `ide-sessions` | out of scope | user decision: only database work is migrated (no editor / Neovim / IDE tooling). Code that already exists stays in the repo but is not extended. `sessions.toml` (ssh / rdp) listed in the palette and launched in an external terminal. No integrated PTY session |
| `ide-plugins` | out of scope | user decision: only database work is migrated (no editor / Neovim / IDE tooling). Code that already exists stays in the repo but is not extended. TOML manifests, listed in the palette, run with file / root / line env. No plugin UI surface |
| `ide-agents` | out of scope | user decision: only database work is migrated (no editor / Neovim / IDE tooling). Code that already exists stays in the repo but is not extended. `agents.toml` launches (cursor, claude, opencode, python, dbt) in a terminal. No agent chat pane |
| `ide-term` | out of scope | user decision: only database work is migrated (no editor / Neovim / IDE tooling). Code that already exists stays in the repo but is not extended. `bridge.py` pty terminal with a 30x110 screen emulation (cursor moves, erase, scroll; colors ignored), driven from palette commands, screen shown in Output. Not an interactive widget: no live keystrokes, no resize, no colors. Not verified with zsh + a heavy user rc (the screen stayed empty) |
| `ide-lsp` | out of scope | user decision: only database work is migrated (no editor / Neovim / IDE tooling). Code that already exists stays in the repo but is not extended. `bridge.py` speaks LSP over stdio (initialize, didOpen, diagnostics, hover, completion, definition, raw requests). **Tested with clangd.** The editor does not show squiggles / hover popups / completion popups yet; results go to Output |
| `ide-dap` | out of scope | user decision: only database work is migrated (no editor / Neovim / IDE tooling). Code that already exists stays in the repo but is not extended. `bridge.py` speaks DAP over stdio (generic request / events). **Tested with `gdb -i dap`** (initialize, launch, breakpoints, stopped event, stack trace; the smoke covers initialize only). No breakpoint gutter, no variables / stack panels |
| `ide-nvim` | out of scope | user decision: only database work is migrated (no editor / Neovim / IDE tooling). Code that already exists stays in the repo but is not extended. headless Neovim with a listen socket: start on the current file, send keys, evaluate expressions, pull the buffer into the editor. **Not the embedded UI** (`--embed` + grid rendering is todo) |
| `ide-config` | partial | connections / snippets / keymap / session / theme files done; the Rust config schema is not read |
| `ide-buffer` | done | text editing lives in the host (`draw_edit`): caret, selection, undo, IME, clipboard |
| `ide-syntax` | partial | SQL highlighting in the host; other languages todo |
| `ide-core` | done | shared types replaced by Lyn records / pipe-delimited rows |

## Known limits (not a plan to leave them)

- Lattice has no `OFFSET`; `UPDATE` / `DELETE` take integer predicates only.
- CLI drivers run one process per statement, so there are no pooled sessions or open transactions across statements.
- The bridge runs one session per kind (`term`, `lsp`, `dap`, `nvim`).
- The Lyn evaluator crashes when a user function call is nested in `sh_eval(str_concat(...))` ([Lyn#544](https://github.com/tobbikz/Lyn/issues/544)); helpers bind it to a local first.
