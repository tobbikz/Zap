# Zap

**Keyboard-first Database Studio** — written entirely in **[Lyn](https://github.com/tobbikz/lyn)** (`.lyn` + SQL packs). The product is `app/**/*.lyn`; Lyn is the runtime.

[![Lyn](https://img.shields.io/badge/language-Lyn-fab283?style=flat-square)](https://github.com/tobbikz/lyn)
[![version](https://img.shields.io/badge/zap-2.0.0-242424?style=flat-square)](https://github.com/tobbikz/zap/releases)
[![license](https://img.shields.io/badge/license-Apache--2.0-blue?style=flat-square)](LICENSE)

| | |
|--|--|
| **Product SSOT** | [`app/`](app/) in this repo |
| **Language / runtime** | [Lyn](https://github.com/tobbikz/lyn) (`lyn` / `lync` + `lyn-tui`) — **not Rust** |
| **Optional mirror** | `lyn` repo → `apps/zap/` (not SSOT) |
| **Config** | `~/.config/zap/datasources.toml` |

> **GitHub language bar:** Linguist does not know **Lyn** yet (`.lyn` is not in [languages.yml](https://github.com/github-linguist/linguist/blob/master/lib/linguist/languages.yml)), so the bar cannot literally say “Lyn” until that lands. This repo’s product sources are `app/**/*.lyn`. `.gitattributes` blocks Rust leftovers / heuristics. Re-index can lag after the Rust-era files were removed.

```bash
# one-time: install Lyn → ~/.local/bin/lyn
curl -fsSL https://raw.githubusercontent.com/tobbikz/lyn/main/scripts/install.sh | bash

git clone https://github.com/tobbikz/zap.git ~/Projects/zap
lyn ~/Projects/zap/app/main.lyn
```

---

## What it is

Terminal Database IDE for DBAs and data engineers on SSH, bastions, and tmux.

| Surface | Job |
|---------|-----|
| **Home** | Datasources · theme · enter Studio |
| **Explorer** | Connection → DBs / schemas / tables · Admin · filter |
| **Structure** | Columns · keys · FKs · props |
| **Console** | SQL buffer · complete · run / explain · txn |
| **Results** | Grid · WHERE / ORDER · edit / apply · export · fullscreen |

Honest bar: day-to-day exec/apply is strongest on **postgres / mysql / sqlite** CLIs. Explorer covers more engines; not every driver is full IDE parity.

---

## Architecture

```mermaid
flowchart TB
  subgraph product [Zap product — this repo]
    APP["app/**/*.lyn SSOT"]
    SQL["ide_db/**/*.sql packs"]
  end
  subgraph runtime [Lyn runtime — github.com/tobbikz/lyn]
    CLI[lyn / lync]
    TUI[lyn-tui]
    OS[process_cli OS kit]
  end
  subgraph data [Host]
    CFG["~/.config/zap/datasources.toml"]
    DB[(psql / mysql / sqlite3 / …)]
  end
  CLI --> APP
  APP --> TUI
  APP --> SQL
  APP --> OS --> DB
  APP --> CFG
```

```mermaid
flowchart LR
  H[Home] -->|Enter| S[Studio]
  S --> E[1 Explorer]
  S --> ST[2 Structure]
  S --> C[3 Console]
  S --> R[4 Results]
  E -->|open table| R
  C -->|Ctrl-Enter / F5| R
  R -->|F / Ctrl-F| FS[Fullscreen]
```

```mermaid
flowchart TB
  subgraph ssot [Product SSOT]
    Z["github.com/tobbikz/zap · app/"]
  end
  subgraph mirror [Optional mirror]
    L["github.com/tobbikz/lyn · apps/zap/"]
  end
  Z -.->|sync copy · not source of truth| L
  Z -->|run| LYN[lyn binary]
  L -->|run| LYN
```

TUI kit: [Lyn `docs/TUI.md`](https://github.com/tobbikz/lyn/blob/main/docs/TUI.md).

---

## Install

### 1. Lyn (required)

```bash
# Linux / macOS
curl -fsSL https://raw.githubusercontent.com/tobbikz/lyn/main/scripts/install.sh | bash
# → ~/.local/bin/lyn
```

Windows (PowerShell):

```powershell
irm https://raw.githubusercontent.com/tobbikz/lyn/main/scripts/install.ps1 -OutFile install-lyn.ps1
.\install-lyn.ps1
```

From a Lyn clone: `cargo build -p lync --bin lyn --release` then `lyn make install`.

### 2. Zap sources

```bash
git clone https://github.com/tobbikz/zap.git ~/Projects/zap
```

### 3. Run

```bash
lyn ~/Projects/zap/app/main.lyn
```

Optional (if you keep a Lyn mirror synced):

```bash
cd ~/Projects/lyn && lyn apps/zap/main.lyn
```

---

## Agent / CLI loop

Zap has no separate agent API yet. Agents should drive the **Lyn CLI** against this tree — headless, deterministic, no TTY required for checks.

| Intent | Command |
|--------|---------|
| Typecheck / load | `lyn --check ~/Projects/zap/app/main.lyn` |
| Headless paint smoke | `LYN_TUI=dump lyn ~/Projects/zap/app/main.lyn` |
| Interactive Studio | `lyn ~/Projects/zap/app/main.lyn` |
| Pack path when cwd ≠ repo | `ZAP_ROOT=~/Projects/zap lyn …` |
| Rebuild Lyn TUI/runtime | `cd ~/Projects/lyn && cargo build -p lync --bin lyn --release && cp target/release/lyn ~/.local/bin/lyn` |

```mermaid
flowchart LR
  A[Agent] --> C{Goal}
  C -->|verify| CHK["lyn --check app/main.lyn"]
  C -->|smoke UI| DUMP["LYN_TUI=dump lyn app/main.lyn"]
  C -->|dogfood| RUN["lyn app/main.lyn"]
  C -->|fix runtime| BL["cargo build -p lync --bin lyn --release"]
```

**Roadmap (agent-friendly CLI):** `lyn zap` / `lyn run zap` so agents do not hard-code clone paths; machine-readable `LYN_TUI=dump` / JSON status; keep product logic in `.lyn`, not a new Rust surface.

Local probes (`app/qa_*.lyn`, `app/_*.lyn`) are for humans/agents in-repo — not the shipped Studio surface.

---

## Keys (Studio)

| Keys | Action |
|------|--------|
| `1`–`4` / `Tab` | Explorer · Structure · Console · Results |
| `i` / `Esc` | Console INSERT · exit edit |
| `h` · `q` | Home · Quit |
| `P` / `Space` / `?` | Palette · Discover · Help |
| `Ctrl-Enter` / `F5` / `r` | Run |
| `E` / `Ctrl-E` | Explain |
| `/` · `o` · `;` | WHERE · ORDER · time |
| `F` / `Ctrl-F` | Results fullscreen |
| `e` · `u` / `U` · `I` / `D` | Edit · apply / undo · insert / delete |
| `Ctrl-T` / `Ctrl-Y` / `Ctrl-R` | Begin / commit / rollback |
| `t` | Cycle theme |

Themes: **black · dark · nord · mocha · tokyo · dracula · white · opencode** (charcoal + peach `#fab283`).

---

## Layout

```text
zap/
├── README.md              ← you are here
├── CHANGELOG.md
└── app/                   ← product SSOT (Lyn package)
    ├── lyn.toml           # name + version
    ├── main.lyn           # entry
    ├── app.lyn            # Home ↔ Studio loop
    ├── studio.lyn · tree.lyn · keymap.lyn · theme.lyn · result.lyn
    ├── datasources.lyn · conn.lyn · engines.lyn · sql_on.lyn · packs.lyn
    ├── admin_tree.lyn · dump_ops.lyn · compare_ops.lyn · wire.lyn
    ├── ide_core/ · ide_core.lyn
    ├── ide_db/            # explorer_sql · admin_sql · compare_sql + *.lyn
    └── qa/                # local probes only (not the Studio surface)
```

Lyn package shape: `lyn.toml` + `main.lyn` + flat product modules + domain folders (`ide_db/`, `ide_core/`) + `qa/` probes.

---

## License

Apache-2.0
