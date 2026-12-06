# Zap

**Lyn app** — keyboard-first Database Studio for DBAs and data engineers who live in SSH, bastions, and tmux.

Product sources: [`app/`](app/) (`*.lyn`). Runtime: [Lyn](https://github.com/tobbikz/lyn).  
**v2.0.0** · Apache-2.0 · [Releases](https://github.com/tobbikz/zap/releases)

<p align="center">
  <img src="assets/hero-results-hover.png" alt="Zap Results grid" width="920" />
</p>

<p align="center"><em>Explorer · Structure · Console · Results — terminal-native, keyboard-first.</em></p>

<p align="center">
  <img src="assets/01-home-black.png" alt="Home" width="280" />
  <img src="assets/02-studio-explorer.png" alt="Studio" width="280" />
  <img src="assets/03-studio-results.png" alt="Results" width="280" />
</p>
<p align="center">
  <img src="assets/04-studio-console.png" alt="Console" width="280" />
  <img src="assets/06-results-fullscreen.png" alt="Results fullscreen" width="280" />
  <img src="assets/12-theme-white.png" alt="White theme" width="280" />
</p>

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

## Install (recommended)

Zap is **not** a separate Cargo binary anymore. You install **Lyn**, then run this repo’s `app/`.

### 1. Install Lyn (one time)

Linux / macOS:

```bash
curl -fsSL https://raw.githubusercontent.com/tobbikz/lyn/main/scripts/install.sh | bash
# → ~/.local/bin/lyn
```

Windows (PowerShell) — Lyn’s installer, not Zap’s:

```powershell
irm https://raw.githubusercontent.com/tobbikz/lyn/main/scripts/install.ps1 -OutFile install-lyn.ps1
.\install-lyn.ps1
```

Or from a Lyn clone: `lyn make install` / `cargo build -p lync --release`.

### 2. Get Zap sources

```bash
git clone https://github.com/tobbikz/zap.git ~/Projects/zap
# keep lyn/apps/zap synced, or always point at this tree
```

### 3. Run Studio

```bash
lyn ~/Projects/zap/app/main.lyn
# or, if apps/zap is synced inside Lyn:
cd ~/Projects/lyn && lyn apps/zap/main.lyn
```

Dump / check:

```bash
LYN_TUI=dump lyn ~/Projects/zap/app/main.lyn
lyn --check ~/Projects/zap/app/main.lyn
```

Config: `~/.config/zap/datasources.toml` (Windows: `%APPDATA%\zap\`).

### Distribution options (roadmap)

| Approach | Pros | Cons |
|----------|------|------|
| **A. Lyn + git clone (current)** | Simple, no Zap binary to ship | Two steps |
| **B. `lyn zap` / `lyn run zap`** | One command after Lyn install; app can ship inside Lyn releases | Needs a small Lyn CLI convention |
| **C. Release tarball `zap-app-*.tar.gz`** | Pin app version; `lyn --run ./zap/app/main.lyn` | Still need Lyn |
| **D. Fat `zap` binary that embeds `.lyn`** | Familiar single binary | Rebuilds the old Rust packaging story; avoid unless forced |

**Recommendation:** stay on **A** now; next step **B** (`lyn` knows where Zap lives / ships `apps/zap` in Lyn releases). Skip fat Zap binaries and the old `.sh`/`.ps1` Zap installers (removed — they downloaded the Rust-era binary and built `ide-app`).

---

## Architecture

```mermaid
flowchart LR
  subgraph human [Operator]
    TTY[Terminal]
  end
  subgraph lyn_rt [Lyn]
    LYNC[lyn / lync]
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
| `1`–`4` / `Tab` | Explorer · Structure · Console · Results (focus only) |
| `i` / `Esc` | Console INSERT edit · exit edit (digits work again) |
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

Built-ins (cycle with `t`): **black** · **dark** · **nord** · **mocha** · **tokyo** · **dracula** · **white** · **opencode** (gray + cobalt; Lyn `lyn-tui` palettes).

---

## Layout (`app/`)

| Paths | Role |
|-------|------|
| `main.lyn`, `app.lyn` | Entry + event loop |
| `studio.lyn`, `tree.lyn`, `keymap.lyn`, `theme.lyn`, … | Studio core |
| `ide_core.lyn` | Product / pane helpers |
| `ide_db/**` | DB depth |
| `_*.lyn` / `qa_*.lyn` | Local probes only |

Short pointer: [`app/README.md`](app/README.md).

---

## Config

```toml
# ~/.config/zap/datasources.toml
# per connection: driver_id, host, port, database, user, …
```

---

## Repo shape

This repository is **Lyn sources + docs** only (`app/`, `README`, `assets/`). Removed: Rust `crates/zap` launcher, Cargo workspace, and the old `scripts/install.{sh,ps1}` that fetched Rust-era binaries.

---

## License

Apache-2.0
