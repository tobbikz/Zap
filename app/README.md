# Zap `app/` — product sources

This directory **is** Zap. Everything here is Lyn (`.lyn` + SQL packs). There is no separate Zap binary — install [Lyn](https://github.com/tobbikz/lyn), then run this tree.

Repo overview, install, and agent CLI: **[../README.md](../README.md)**.

```bash
lyn ~/Projects/zap/app/main.lyn
lyn --check ~/Projects/zap/app/main.lyn
LYN_TUI=dump lyn ~/Projects/zap/app/main.lyn
```

`lyn.toml` pins the app name/version (`zap` / **2.0.0**). Config lives at `~/.config/zap/datasources.toml`.

---

## Surfaces

```text
Home (datasources · Workspaces / Recents / Favorites)
  └─ Enter → Studio
       ├─ 1 Explorer   connection → schemas / tables / Admin
       ├─ 2 Structure  columns · keys · FKs · props
       ├─ 3 Console    SQL buffer · run / explain · txn
       └─ 4 Results    grid · WHERE / ORDER / time · edit · export
```

| Surface | Job |
|---------|-----|
| **Home** | Pick a source, cycle theme (`t`), open Studio (`Enter`) |
| **Explorer** | Tree nav, filter (`/`), collapse (`z`), open table / Admin |
| **Structure** | Inspect selected object / connection props |
| **Console** | Edit SQL, complete (`Tab`), run (`Ctrl-Enter` / `F5`), history |
| **Results** | Browse rows, filter, page, edit/apply, fullscreen (`F` / `Ctrl-F`) |

Themes (cycle `t`): **black · dark · nord · mocha · tokyo · dracula · white · opencode** (charcoal + peach).

---

## Layout

| Path | Role |
|------|------|
| `main.lyn` | Entry — prints version, runs `app.run_scripted` |
| `app.lyn` | TUI event loop: Home ↔ Studio, keymap dispatch, paint |
| `studio.lyn` | Results / console / pickers / fullscreen / filters / edits |
| `tree.lyn` | Explorer tree, structure rebuild, open-table path |
| `keymap.lyn` | Key → action maps (Home + Studio panes) |
| `theme.lyn` | Theme names, masthead, footers |
| `datasources.lyn` / `conn.lyn` | Sources file + connection helpers |
| `engines.lyn` / `sql_on.lyn` / `packs.lyn` | Exec, SQL-on-CLI, cloud/engine packs |
| `result.lyn` | Result grid helpers |
| `palette.lyn` / `widgets.lyn` / `anim.lyn` | Command palette, chrome, motion |
| `wire.lyn` | Optional Lyn/Zap peer inbox drain |
| `admin_tree.lyn` / `dump_ops.lyn` / `compare_ops.lyn` | Admin leaves, dump/restore, schema compare |
| `ide_core.lyn` (+ `ide_core/`) | Product name/version, pane helpers |
| `ide_db/**` | DB depth: explorer SQL, admin SQL, compare SQL, engines |
| `qa_*.lyn` / `_*.lyn` | Local probes only — not the product surface |

### `ide_db/`

SQL packs and deeper DB logic the Studio calls into:

| Area | Contents |
|------|----------|
| `explorer_sql/` | Per-engine catalog queries (Postgres, MySQL, SQLite, MSSQL, DuckDB, ClickHouse, Mongo, Redis, ES, Snowflake, Trino, BigQuery, …) |
| `admin_sql/` | Health / roles / activity leaves for Admin tree |
| `compare_sql/` | Schema-diff building blocks |
| `*.lyn` | Explorer, dump/restore, paging, charts, secrets, persona, … |

Honest bar: day-to-day exec/apply is strongest on **postgres / mysql / sqlite** CLIs. Explorer coverage is wider; not every driver is full IDE parity.

---

## Key bindings (Studio)

| Keys | Action |
|------|--------|
| `1`–`4` / `Tab` | Explorer · Structure · Console · Results (focus only) |
| `i` / `Esc` | Console INSERT · exit edit |
| Admin actions | Connection · Dump · Restore · Compare · Maintenance → **modal** (Enter edit · F5 apply) |
| `h` · `q` | Home · Quit |
| `P` / `Space` / `?` | Palette · Discover · Help |
| `Ctrl-Enter` / `F5` / `r` | Run |
| `E` / `Ctrl-E` | Explain |
| `/` · `o` · `;` | WHERE · ORDER · time range |
| `n` / `b` · `G` | Page next / prev · jump |
| `F` (Results) / `Ctrl-F` | Results fullscreen |
| `f` · `p` | Density · pin columns |
| `e` · `u` / `U` · `I` / `D` | Edit · apply / undo · insert / delete row |
| `y` / `Y` · `x` / `X` · `c` | Yank · export · chart |
| `Ctrl-T` / `Ctrl-Y` / `Ctrl-R` | Begin / commit / rollback |
| `Ctrl-B` / `Ctrl-S` / `Ctrl-L` / `Ctrl-H` | DB · schema · limit · history |
| `Ctrl-←/→` · `Ctrl-↑/↓` | Resize splits / Results height |
| `t` | Cycle theme |

Home: `Enter` open Studio · `a` add source · `t` theme · `Tab` workspaces · `Space` keys · `q` quit.

---

## Dev loop

```bash
# syntax / load check
lyn --check app/main.lyn

# headless paint smoke
LYN_TUI=dump lyn app/main.lyn

# interactive
lyn app/main.lyn
```

Keep product logic in the modules above. Prefer extending `studio.lyn` / `tree.lyn` / `keymap.lyn` over growing one-off `_*.lyn` scripts. Put engine-specific SQL under `ide_db/explorer_sql/` or `admin_sql/` with the existing naming pattern.

TUI kit reference: [Lyn `docs/TUI.md`](https://github.com/tobbikz/lyn/blob/main/docs/TUI.md).

---

## License

Apache-2.0 — same as the repo root.
