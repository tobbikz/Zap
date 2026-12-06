# Zap

**Lyn app** — keyboard-first Database Studio for DBAs and data engineers who live in SSH, bastions, and tmux.

Product sources: [`app/`](app/) (`*.lyn`). Runtime: [Lyn](https://github.com/tobbikz/lyn) (`lync` + `lyn-tui`).  
**v2.0.0** · Apache-2.0 · [Releases](https://github.com/tobbikz/zap/releases)

<p align="center">
  <img src="assets/hero-results-hover.png" alt="Zap Results grid" width="920" />
</p>

<p align="center"><em>Explorer · Structure · Console · Results — terminal-native, keyboard-first.</em></p>

---

## Why Zap

| | **Zap** | Typical desktop IDE |
|--|--|--|
| Latency | Instant TUI; SSH-friendly | Heavy GUI |
| Input | Keyboard-first | Mouse + menus |
| Footprint | Lyn binary + `.lyn` app | Multi-GB IDE |
| Remote | Same UX on bastion | RDP / tunnels |

DataGrip (and friends) stay excellent for heavy GUI modeling. For the daily loop — connect, browse, filter, edit, explain, export — Zap stays open. No splash. No wizard.

---

## Run (Lyn)

```bash
cd ~/Projects/lyn
cargo build -p lync
./target/debug/lync --run apps/zap/main.lyn
# or: ./target/debug/lync --run ~/Projects/zap/app/main.lyn
```

Dump / check:

```bash
LYN_TUI=dump ./target/debug/lync --run apps/zap/main.lyn
cargo test -p lyn --test zap_app
```

**Do not use `cargo run -p zap` for Studio.** That thin crate is deprecated glue. Daily dogfood is **`lync`**.

Keep `~/Projects/lyn/apps/zap` synced with this repo’s [`app/`](app/).

---

## Install notes

Historical release binaries (`zap-linux-x86_64`, etc.) may still exist on GitHub Releases from the Rust era. **Canonical Studio is Lyn:**

1. Install / build [Lyn](https://github.com/tobbikz/lyn) (`lync`)
2. Run `lync --run …/zap/…/main.lyn` as above
3. Config: `~/.config/zap/datasources.toml` (Windows: `%APPDATA%\zap\`)

Optional helper scripts under [`scripts/`](scripts/) may still download a `zap` binary; prefer `lync` for the Lyn product.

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

TUI kit: [Lyn `docs/TUI.md`](https://github.com/tobbikz/lyn/blob/main/docs/TUI.md).

---

## Studio surfaces

| Surface | What |
|---------|------|
| **Home** | Datasources, enter Studio, theme |
| **Explorer** | Connection → schemas/tables · filter · Admin · collapse |
| **Structure** | Columns / keys / FKs |
| **Console** | SQL buffer · completions · run / explain · txn · pickers |
| **Results** | Grid · WHERE / ORDER / time · paging · edit/apply · export · chart · fullscreen |

Honest bar: dump smoke ≠ full vendor-IDE parity on every engine. Exec/apply leans on **postgres / mysql / sqlite** CLIs; Explorer is still PG-shaped for some non-PG drivers.

---

## Keys

| Keys | Action |
|------|--------|
| `1`–`4` / `Tab` | Explorer · Structure · Console · Results |
| `h` · `q` | Home · Quit |
| `P` / `Space` / `?` | Palette · Discover · Help |
| `Ctrl-Enter` / `F5` / `r` | Run |
| `E` / `Ctrl-E` | Explain |
| `/` · `o` · `;` | WHERE · ORDER · time range |
| `n` / `b` · `G` | Page next/prev · jump page |
| `F` (Results) / `Ctrl-F` | Results fullscreen |
| `f` | Density |
| `e` · `u` / `U` · `I` / `D` | Edit · apply / undo · insert / delete row |
| `Enter` | Open / inspect |
| `y` / `Y` · `x` / `X` · `c` | Yank · export · chart |
| `.` · `m` / `M` | Sort · mark / row diff |
| `Ctrl-T` / `Ctrl-Y` / `Ctrl-R` | Begin / commit / rollback |
| `Ctrl-B` / `Ctrl-S` / `Ctrl-L` / `Ctrl-H` / `Ctrl-U` | DB · schema · limit · history · tabs |
| `Ctrl-←/→` · `Ctrl-↑/↓` | Resize splits / Results height |
| `t` | Cycle theme |

---

## Themes

Built-ins (cycle with `t`, or palette): **black** · **dark** · **nord** · **mocha** · **tokyo** · **dracula** · **white**.

Lyn palettes ship in `lyn-tui`. Prefer the keyboard cycle over editing TOML unless you know the Lyn theme surface.

---

## Layout (`app/`)

| Paths | Role |
|-------|------|
| `main.lyn`, `app.lyn` | Entry + event loop |
| `studio.lyn`, `tree.lyn`, `keymap.lyn`, `theme.lyn`, … | Studio core |
| `ide_core.lyn` | Product / pane helpers |
| `ide_db/**` | DB depth (engines, SQL packs, charts, …) |
| `_*.lyn` / `qa_*.lyn` | Local probes only |

Module map and deeper Lyn notes: [`app/README.md`](app/README.md).

---

## Config

```toml
# ~/.config/zap/datasources.toml
# per connection: driver_id, host, port, database, user, …
```

---

## Out of scope

- Code/SSH IDE crates (git / lsp / nvim / …) — removed  
- Rust v1 `archive/` — removed  
- Treating `crates/zap` or old release `zap` binaries as the Lyn Studio product  

---

## License

Apache-2.0
