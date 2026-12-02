# Zap → Lyn FILE→API map

Skimmed real sources under `/home/iks/Projects/zap/crates/*/src` + `docs/FEATURES.md` + `ide-ui/keymap.rs`.  
LOC = `wc -l` (may include trailing tests). Tags: **UI** | **DB** | **HOST** | **CORE** | **STUB_OK** (HOST = OS/driver/PTY; STUB_OK = mockable in Lyn TUI). No invented APIs.

---

## Studio surfaces (TUI must implement)

From `docs/FEATURES.md`:

| Surface | What |
|---------|------|
| **Home** | Sources, Recents, Favorites, connection health |
| **Explorer** | Object tree, accents, RO/role, DDL, create/drop/alter |
| **Structure** | Columns / keys / indexes (Console FROM or Explorer sel) |
| **Console** | Multi-tab SQL, syntax, completions, lim, DB/schema chips |
| **Results** | Grid, WHERE/ORDER, density, paging, inspect, charts, edits |
| **Agents** | Recipe / dbt / ask→SQL workflows |
| **Sessions** | Session list / attach |
| **Terminal** | Embedded shell |

App boot (`App::run`): forces `ProductMode::Database` + `DbSurface::Home`. Studio panes via `Focus::{Database,Structure,Editor,Results}` (`1`–`4` / Tab / `CycleDbPane`).

---

## Keybindings (FEATURES + keymap)

### FEATURES.md cheat sheet
`Ctrl-P` palette · `Space` discover · `Ctrl-W` close SQL tab · `Shift-T` theme · `1`–`4` Explorer/Structure/Console/Results · `Tab` cycle panes · `F5`/`Ctrl-↵` run · `Enter` inspect/open · `w`/`o` WHERE/ORDER · `m` Results actions · `f` fullscreen Results · `?` help · `Esc` back/cancel.

### `ide_ui::keymap` — types
- `KeyContext` (~35): Normal, Insert, Command, Palette, Tree, Diagnostics, Git, Search, Terminal, Outline, Debug, Sessions, SessionForm, Agents, AgentForm, Rename, Database, Results, Find, Replace, Commit, DbConnect, CreateObject, EditCell, EditTableFilter, Settings, OpenFolder, ImportCsv, RestoreDump, SchemaDiff, DataCompare, QueryParams, ConfirmDelete, SaveMaterialize, BrainAsk
- `Action` (~180): Quit…NarrowColumn (product tabs, studio, results, sessions, agents, git, debug, clipboard, create-object, explorer filters, charts…)
- `Keymap::context(Mode,Focus)`, `Keymap::map(ctx, KeyEvent)`

### Studio-critical bindings (from map)
**Database:** ↑↓ · Enter open · `2` Console · `3` Results · `r` refresh · `e` edit src · `p` props · `d` DDL · `n` create · `b`/`s` DB/schema · `o` objects · `/` filter · `f` type filter · `U` system schemas · `c`/`C` collapse · Tab cycle · Esc Home · Del/`x` delete src · `Ctrl-P` palette · `Ctrl-Shift-P` objects · `Ctrl-Shift-A` everywhere · run chords · `Ctrl-[`/`]` cycle source · `Space`/`T`/`?`.

**Results:** page `[`/`]` · run/refresh · `Ctrl-S`/`a` apply · `i` edit cell · Enter modal · yank `y`/`Y` · `w`/`o`/`t` filters · `m` actions · charts `c`/`C`/`V`/`L` · `P` pin · `D` density · `S` sort · `>`/`<` col width · txn `x`/`X` · `K` kill · Esc cancel.

**Sessions / Agents / Terminal:** connect/launch · add/edit/delete · tab `[`/`]`/`w` · Terminal `Ctrl-\`` leave (raw bytes else).

**Palette modes to clone:** Commands, Files, CodeActions, Projects, Workspaces, DbObjects, Create, SearchEverywhere, ConsoleDatabase, ConsoleSchema, ResultsActions.

---

## FILE → API (each src .rs)

### crates/ide-core/src/lib.rs — 414 — **CORE**
- `PRODUCT_NAME`/`PRODUCT_BIN`; `config_dir`/`cache_dir`; `write_atomic`/`harden_private_file`
- `IdeError`/`IdeResult`; `expand_path`; `language_from_path` → `LanguageId` (+`lsp_id`)
- `Mode` (Normal…CreateObject incl. DbConnect, EditCell, QueryParams, BrainAsk, Session/Agent forms, EditTableFilter)
- `ProductMode`, `CodeSurface`, `DbSurface`, `Focus`, `Sidebar`, `BottomPanel`, `TableFilterField`
- `Cursor`, `ByteRange`

### crates/ide-config/src/lib.rs — 528 — **CORE**
- `IdeConfig` {theme, editor, code, languages, keymaps, recents, database, load_corrupt}
- `ThemeConfig`/`IconPref`, `EditorConfig`, `CodeConfig` (nvim), `DatabaseConfig` (timeout, widths, results_pct, select_limit, tool_paths)
- `LanguageServerConfig` + default rust/python/ts/go/clangd/lua
- `IdeConfig::{config_path,load,load_from,parse_toml,save,server_for_*,remember_*,forget_project}`

### crates/ide-buffer/src/lib.rs — 720 — **CORE** / **STUB_OK**
- `BufferId`, `Buffer` (ropey, cursors, dirty, version, undo/redo)
- Edit/nav: insert_*/backspace/delete, move_*, find/replace, `apply_text_edits`, `save`
- `BufferSet`: open/close/force_close, next/prev, active accessors

### crates/ide-syntax/src/lib.rs — 349 — **CORE** / **STUB_OK**
- `HighlightKind` {Keyword…Default}, `HighlightSpan{start_col,end_col,kind}`
- `Highlighter::new` / `highlight_lines` via tree-sitter per `LanguageId`

### crates/ide-ui/src/lib.rs — 7265 — **UI**
- Mods/reexports: create_dialect, icons, theme, keymap, palette, forms, widgets, anim
- `FindTarget`, `StatusTone`/`StatusMessage`, `SplitState`, **`UiState`** (all chrome/modal/studio/results/home fields)
- `HomePane`, `HomeSourceRow`, `home_source_rows`/`home_row_for_source`, `HomeRecentSlot`
- `RenderCtx`, `render`, admin modal paging helpers; render_* for Home/Studio/Explorer/Structure/Console/Results/Sessions/Agents/overlays

### crates/ide-ui/src/keymap.rs — 998 — **UI** / **STUB_OK**
- `KeyContext`, `Action` (~180), `Keymap::{context,map}` — central binding table (see above)

### crates/ide-ui/src/palette.rs — 1790 — **UI** / **STUB_OK**
- `PaletteMode` (Commands…ResultsActions), `Palette`
- open_commands/files/projects/db_objects/create/search_everywhere/console_*/results_actions
- refilter, move_up/down, push_char/backspace, cycle_everywhere_scope, selected_item

### crates/ide-ui/src/theme.rs — 1152 — **UI** / **STUB_OK**
- Built-ins: black, white, zap, dark, nord, catppuccin-mocha, tokyo-night, dracula, light, high-contrast
- `Palette`, `ThemeMode`, `GlyphSet`/`FontClass`; color getters; `list_themes`/`cycle_theme`/`set_mode_name`
- glyph/icon/truecolor/border/caret/select helpers

### crates/ide-ui/src/theme_custom.rs — 344 — **UI** / **STUB_OK**
- `OwnedPalette`, `themes_dir`, `reload_customs`/`customs`/`create_custom_theme`/`valid_theme_name`

### crates/ide-ui/src/db_connect_form.rs — 837 — **UI** / **STUB_OK**
- `DbConnectForm` (driver/host/auth/ssl/ssh/role/accent/test_feedback)
- field cycle, `cycle_driver`/`cycle_role`/`cycle_ssl_mode`, `from_source`/`fresh`

### crates/ide-ui/src/create_object_form.rs — 1321 — **UI** / **STUB_OK**
- `CreateObjectKind` {Database…Tablespace}, `CreateObjectForm` field/flag navigation

### crates/ide-ui/src/create_dialect.rs — 1313 — **UI** / **STUB_OK**
- `supports_kind`, `create_menu_ids`, `column_types`/`cycle_column_type`/`emit` DDL
- role attr helpers per PG/MSSQL/MySQL, `footer_hint`, `default_schema`

### crates/ide-ui/src/icons.rs — 345 — **UI** / **STUB_OK**
- Icon consts (CONNECTIONS, SERVER, DATABASE, SCHEMA, TABLE, VIEW, COLUMN, ADMIN, …)
- `chevron_down`/`chevron_right`/`run_glyph`

### crates/ide-ui/src/widgets.rs — 110 — **UI** / **STUB_OK**
- `paint_l0`, `paint_scrim`/`paint_scrim_solid`, `modal_chrome`

### crates/ide-ui/src/anim.rs — 96 — **UI** / **STUB_OK**
- `Anim::{new,frame,braille,pulse_phase}`, `animations_enabled`, `BRAILLE`

### crates/ide-db/src/lib.rs — 16710 — **DB** / **HOST**
- Private mods + pub use: brain_ask, datagrip, er_canvas, oauth, secrets, snippets, query_params/paging, persona, explain/chart glyphs, schema_cache, cli_tools
- `DbDriver` (12 engines), `DataSource`, `SourceRole`, tree/structure/SqlTab/QueryResult/ConnHealth
- `DbWorkspace` (~176 pub methods): sources, connect/SSH, execute/cancel, tabs, structure, filters, txn, edits/apply, export/import, dump/diff/compare, health, bookmarks, migrations, fan-out
- SQL consts for PG/MySQL/CH/MSSQL health/admin; `format_sql_light`, `is_read_only_sql`, `statement_at_cursor_text`

### crates/ide-db/src/engines.rs — 1015 — **DB** / **HOST**
- `MssqlClient`, `ClickhouseHttp::{from_source,with_database}`
- `connect_mssql`, `exec_mssql`/`exec_mssql_showplan`, `exec_clickhouse`
- mssql/ch databases/schemas/tables/columns + show_create helpers

### crates/ide-db/src/alt_engines.rs — 1700 — **DB** / **HOST**
- `DuckDbConn`, `RedisConn`, `MongoConn`; connect/ping/exec for DuckDB/Redis/Mongo
- `exec_snowflake`/`exec_bigquery` + configured checks; tree introspect helpers
- `is_*_read_only`, `parse_redis_args`, `mongo_find`

### crates/ide-db/src/http_engines.rs — 457 — **DB** / **HOST**
- `HttpSqlConn`, `connect_http`/`ping_http`/`exec_http`
- `elasticsearch_indices`, `trino_catalogs`/`trino_schemas`/`trino_tables`

### crates/ide-db/src/schema_cache.rs — 669 — **DB** / **STUB_OK**
- `SchemaNameCache`, `SqlCompletionItem`
- `sql_identifier_prefix`, `expecting_relation`; warm/refresh + `sql_completions` on workspace

### crates/ide-db/src/persona.rs — 1103 — **DB** / **STUB_OK**
- `PersonaConfig::{load,save}`; audit log/export; PII mask; quality_strip; chart_typed
- recipes/dbt/BI/Airflow/model registry; codegen; golden_diff; fanout assert; CDC/privilege SQL
- lineage/naming/onboarding; webhooks; signed pack export/verify; diagnose_pack_template

### crates/ide-db/src/query_paging.rs — 279 — **DB** / **STUB_OK**
- `RESULT_PAGE_SIZE`, `MAX_FETCH_ROWS`, `SELECT_LIMIT_PRESETS`
- `paginate_select_sql(_for)`, `is_paged_query`, `has_limit_clause`, `next_select_limit_preset`

### crates/ide-db/src/query_params.rs — 437 — **DB** / **STUB_OK**
- `detect_query_params`, `sql_has_query_params`, `query_param_prompt_seed`, `substitute_query_params`, `sql_string_literal`

### crates/ide-db/src/result_chart.rs — 296 — **UI** / **STUB_OK**
- `CHART_KINDS`; `chart_result(_n)`, `chart_kind(_n)`, `latency_sparkline`, `selection_stats`

### crates/ide-db/src/er_canvas.rs — 129 — **UI** / **STUB_OK**
- `render_er_canvas(...)` ASCII ER sketch

### crates/ide-db/src/explain_format.rs — 199 — **DB** / **STUB_OK**
- `postgres_explain_grid`, `explain_visual_ascii`

### crates/ide-db/src/cli_tools.rs — 153 — **HOST**
- `resolve_tool`, `which_on_path`, `missing_tool_hint` (pg_dump etc.)

### crates/ide-db/src/datagrip.rs — 506 — **HOST** / **STUB_OK**
- `datagrip_detected`, `discover_datagrip_xmls`, `parse_datagrip_xml` → `Vec<DataSource>`

### crates/ide-db/src/oauth.rs — 173 — **HOST**
- `authorize_url`/`bigquery_authorize_url`, `open_browser`, `apply_pasted_token`, `load_persisted_tokens`

### crates/ide-db/src/secrets.rs — 100 — **HOST** / **CORE**
- `resolve_password`, `store_password_for_save`, `remove_password`, `has_vault_password`, `password_display_hint`

### crates/ide-db/src/snippets.rs — 49 — **STUB_OK**
- `snippets_dir`, `list_snippets`, `ensure_example_snippet`

### crates/ide-db/src/brain_ask.rs — 89 — **HOST** / **STUB_OK**
- `brain_ask(query) -> Result<String>` (optional RAG)

### crates/ide-db/src/draw_glyphs.rs — 45 — **UI** / **STUB_OK**
- `set_rich_blocks`/`rich_blocks`, `bar`/`shade`/`spark*`/`pie_wedge`

### crates/ide-app/src/app.rs — 12946 — **UI** / **HOST**
- `App` owns workspace/buffers/db/ui/highlighter/lsp/git/search/term/sessions/agents/dap/config/plugins/nvim + pending query/plugin/health ticks
- Screens: Home ↔ Studio (`enter_db_studio`/`go_db_home`), Code Home/Editor, product toggle
- `handle_action` SSOT for Action→state; `run_query*` / cancel; SQL edit/clipboard; results edit/chart/export
- Palettes, connect/create/dump/diff/compare/health/admin, sessions/agents forms, settings/theme
- `pub async fn run` → event_loop (Zap boot skips nvim/LSP stack)

### crates/ide-app/src/main.rs — 85 — **HOST**
- CLI help/version/workspace; tracing to cache log; `app::run`; avoid Downloads/Desktop/tmp default root

### crates/ide-app/src/host.rs — 351 — **HOST**
- `ConsoleGuard`/`install_console`; `apply_icons`; `detect_truecolor`; `keyboard_protocol`; Windows VT/font

### crates/ide-sessions/src/lib.rs — 578 — **HOST** / **STUB_OK**
- `SessionKind::{Ssh,Rdp}`, `SessionProfile`, `SessionsFile` (`sessions.toml`)
- `LiveSsh`/`LiveRdp`, `SessionManager` CRUD/connect/tabs/resize/reap
- `ConnectOutcome`, `sessions_path`, `find_rdp_client`; SSH via TerminalPane

### crates/ide-agents/src/lib.rs — 553 — **HOST** / **STUB_OK**
- `AgentKind::{Cursor,Claude,Opencode,Custom}`, `AgentProfile`, `AgentsFile`
- `LiveAgent`, `AgentManager` CRUD/launch/tabs; `LaunchOutcome`
- `default_profiles`, `db_context_seed`, `agents_path`

### crates/ide-term/src/lib.rs — 386 — **HOST**
- `TerminalPane::{spawn,spawn_command,resize,write_*,visible_lines,scroll_*}`
- `default_shell`; portable-pty + reader ring

### crates/ide-fs/src/lib.rs — 315 — **HOST** / **STUB_OK**
- `FileNode`, `Workspace`, `FlatEntry`; open/rebuild/nav/toggle/refresh
- `list_workspace_files`, `strip_extended_prefix`

### crates/ide-git/src/lib.rs — 326 — **HOST**
- `FileStatus`, `GitFile`, `GitState` — discover/refresh/stage/commit/push/pull/blame/branches

### crates/ide-search/src/lib.rs — 101 — **HOST** / **STUB_OK**
- `SearchHit`, `SearchState::{move_*,selected_hit}`, `search_project`

### crates/ide-plugins/src/lib.rs — 198 — **HOST** / **STUB_OK**
- `PluginManifest`, `PluginCommand`, `PluginHost::{load,all_commands,run}`

### crates/ide-lsp/src/lib.rs — 123 — **HOST**
- Reexport client types; `LspManager`; `config_for_path`

### crates/ide-lsp/src/client.rs — 779 — **HOST**
- `DiagnosticItem`, `CompletionItemView`, `InlayHintView`, `SymbolItem`, `LspEvent`
- `LspClient`: start, did_*, completion, hover, goto, format, rename, code_actions, inlays, symbols, poll

### crates/ide-dap/src/lib.rs — 414 — **HOST**
- `Breakpoint`, `StackFrameView`, `VariableView`, `DapEvent`, `DapClient`, `find_adapter`
- start/launch/breakpoints/continue/step/stack/variables/poll

### crates/ide-nvim/src/lib.rs — 730 — **HOST**
- Reexport grid/launch; `NvimBufInfo`, `NvimSession` (start/input/command/open_file/dirty/diags/quit)
- `key_to_nvim`, `is_host_chord`, `which_nvim`

### crates/ide-nvim/src/grid.rs — 301 — **UI** / **HOST**
- `CellAttr`, `NvimCell`, `NvimGrid::{resize,snapshot,set_mode,apply_event}`

### crates/ide-nvim/src/launch.rs — 124 — **HOST**
- `NvimLaunchConfig`, `resolve_nvim_bin`, `detect_astronvim`

---

## App state machine (compact)

```
run() → Database/Home
  ├─ enter_db_studio → Studio (Explorer|Structure|Console|Results)
  │     Tab/1-4/cycle_db_pane · fullscreen · run_query · Modes(modals)
  ├─ go_db_home / Esc(Explorer) → Home
  ├─ toggle_product_mode ↔ Code/{Home,Editor} (nvim optional)
  └─ handle_action(Action) → db/ui mutations → ide_ui::render
```

`DbWorkspace` engines: sqlx PG/MySQL/SQLite · engines MSSQL+CH · alt DuckDB/Redis/Mongo/Snowflake/BQ · http ES/Trino.

---

## Lyn port reading (from real surface only)

1. Clone **Studio surfaces + Keymap Database/Results/Home + Palette modes + UiState overlays**.
2. Clone **CORE enums/types** and **DbWorkspace public ops** that `handle_action` calls.
3. **STUB_OK first:** buffer/syntax/theme/palette/forms/paging/params/persona charts; mock drivers.
4. Defer **HOST:** real engines, SSH tunnels, PTY term/sessions/agents, nvim/lsp/dap/git, oauth, dump CLIs.
5. Behavior SSOT = `app.rs` actions; data SSOT = `ide-db`; paint/keys SSOT = `ide-ui`.

49 files · ~61k LOC.
