# Zap (Lyn)

Canonical **keyboard-first Database Studio** — a Lyn app (`*.lyn`). Runtime is [Lyn](https://github.com/tobbikz/lyn) (`lync` + `lyn-tui`). There is no Zap Studio Cargo product surface: dogfood with **`lync`**, not `cargo run -p zap`.

| | |
|--|--|
| **Entry** | [`main.lyn`](main.lyn) → `app.run_scripted` (live TTY or dump) |
| **UI** | Lyn TUI — [`docs/TUI.md`](https://github.com/tobbikz/lyn/blob/main/docs/TUI.md) (`tui_*`, Buffer, crossterm) |
| **SQL** | Neutral host kits (`sql_*` / `db_*`) — Zap orchestrates |
| **Config** | `~/.config/zap/datasources.toml` |
| **Version** | 2.0.0 |

---

## Run

```bash
cd ~/Projects/lyn
cargo build -p lync
./target/debug/lync --run apps/zap/main.lyn
```

Same sources as this folder (keep `lyn/apps/zap` synced, or pass an absolute path):

```bash
./target/debug/lync --run ~/Projects/zap/app/main.lyn
```

Dump / automated check:

```bash
LYN_TUI=dump ./target/debug/lync --run apps/zap/main.lyn
cargo test -p lyn --test zap_app
```

**Home:** Enter studio · Tab · `t` theme · `q`  
**Studio:** Explorer / Structure / Console / Results · see keys below

---

## Architecture

```mermaid
flowchart LR
  subgraph human [Operator]
    TTY[Terminal]
  end
  subgraph lyn_rt [Lyn]
    LYNC[lync]
    TUI[lyn-tui]
    OS[process_cli OS kit]
  end
  subgraph zap_app [Zap app/*.lyn]
    MAIN[main.lyn]
    APP[app.lyn]
    STU[studio / tree / keymap]
    DB[ide_db + sql_on / packs]
  end
  subgraph data [Data]
    CFG["~/.config/zap/datasources.toml"]
    CLI[psql / mysql / sqlite3 / …]
  end
  TTY --> LYNC
  LYNC --> MAIN --> APP --> STU
  APP --> TUI
  STU --> DB
  DB --> OS --> CLI
  DB --> CFG
```

```mermaid
flowchart TB
  HOME[Home · datasources]
  HOME -->|Enter| STUDIO
  subgraph STUDIO [Studio]
    E[Explorer]
    S[Structure]
    C[Console]
    R[Results]
  end
  E -->|open table| R
  C -->|Ctrl-Enter / F5| R
  R -->|/ WHERE · o ORDER · ; time| R
  R -->|F / Ctrl-F| FS[Results fullscreen]
```

```mermaid
sequenceDiagram
  participant U as User
  participant L as lync
  participant M as main.lyn
  participant A as app.lyn
  participant T as lyn-tui
  U->>L: --run apps/zap/main.lyn
  L->>M: check + run
  M->>A: run_scripted
  A->>T: tui_open / paint / poll
  A->>A: keymap → studio/tree/sql_on
```

---

## Layout

| Area | Paths | Role |
|------|--------|------|
| Entry | `main.lyn`, `app.lyn` | Boot + paint/event loop |
| Studio core | `studio.lyn`, `tree.lyn`, `keymap.lyn`, `theme.lyn`, `conn.lyn`, `datasources.lyn`, `sql_on.lyn`, `packs.lyn`, `engines.lyn`, `result.lyn`, `admin_tree.lyn`, … | Daily DB IDE |
| Helpers | `ide_core.lyn` | Product name / pane ids |
| DB depth | `ide_db/**` | Engines, explorer SQL, charts, secrets, dump helpers |
| Probes | `_*.lyn`, `qa_*.lyn` | Local smoke only — not product UX |

Only `ide_*` left on purpose: **`ide_core`** + **`ide_db`**. Code/SSH mirrors (`git` / `lsp` / `nvim` / …) and the Rust v1 `archive/` tree were removed.

```mermaid
flowchart TB
  subgraph live [Live Studio]
    app.lyn
    studio.lyn
    tree.lyn
    keymap.lyn
    theme.lyn
    conn.lyn
    datasources.lyn
    sql_on.lyn
    packs.lyn
    engines.lyn
    result.lyn
    ide_core.lyn
    ide_db
  end
  app.lyn --> ide_core.lyn
  app.lyn --> studio.lyn
  app.lyn --> tree.lyn
  studio.lyn --> ide_db
  studio.lyn --> sql_on.lyn
```

---

## Capabilities

| Surface | What |
|---------|------|
| **Home** | Datasources, enter Studio, theme |
| **Explorer** | Connection → schemas/tables · filter `/` · type filter · Admin · collapse |
| **Structure** | Columns / keys / FKs for selected table |
| **Console** | SQL buffer · caret/selection · Tab complete · Ctrl-Enter / F5 run · explain · txn · pickers (db/schema/limit/history/tabs) |
| **Results** | Grid · WHERE / ORDER / `;` time · paging · density · pin · yank · cell edit/apply · export · chart · fullscreen |

Honest bar: dogfood / dump smoke ≠ full vendor-IDE parity on every engine. Exec/apply today leans on **postgres / mysql / sqlite** CLIs; Explorer is still PG-shaped for some non-PG drivers.

---

## Keys (Studio)

| Keys | Action |
|------|--------|
| `1`–`4` / `Tab` | Explorer · Structure · Console · Results |
| `h` | Home |
| `q` | Quit |
| `P` / `Space` / `?` | Palette · Discover · Help |
| `Ctrl-Enter` / `F5` / `r` | Run |
| `E` / `Ctrl-E` | Explain |
| `/` · `o` · `;` | WHERE · ORDER · time range |
| `n` / `b` · `G` | Page next/prev · jump page |
| `F` (Results) / `Ctrl-F` | Results fullscreen |
| `f` | Density |
| `e` · `u` / `U` · `I` / `D` | Edit cell · apply / undo · insert / delete row |
| `Enter` | Open / inspect cell |
| `y` / `Y` · `x` / `X` · `c` | Yank · export · chart |
| `.` · `m` / `M` | Sort · mark / row diff |
| `Ctrl-T` / `Ctrl-Y` / `Ctrl-R` | Begin / commit / rollback txn |
| `Ctrl-B` / `Ctrl-S` / `Ctrl-L` / `Ctrl-H` / `Ctrl-U` | DB · schema · limit · history · tabs |
| `Ctrl-←/→` · `Ctrl-↑/↓` | Resize columns · Results height |
| `t` | Theme |

Explorer: `F` cycles type filter (when not in Results). Console: arrows move caret; `Ctrl-A` select; `Esc` cancels edit/modals.

---

## Config

```toml
# ~/.config/zap/datasources.toml
# driver_id, host, port, database, user, … per connection
```

Shared path with historical Rust Zap; Lyn Studio reads the same file via `datasources.lyn`.

---

## Out of scope

- Full IDE mirrors (git / lsp / nvim / term / agents / sessions) — deleted
- Deep Admin parity on every vendor engine
- Treating `crates/zap` as the product binary — use **`lync`**
