# Zap Lyn architecture

Product code lives under **`app/**/*.lyn`**. Runtime is **Lyn** (`lync` + `lyn-tui`). Zap does not own a Studio Cargo workspace anymore.

## System context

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

## Studio surfaces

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

## Module map (live vs stub)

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
    ide_db
  end
  subgraph stub [OOS stubs — ignore for DB DoD]
    ide_git.lyn
    ide_lsp.lyn
    ide_nvim.lyn
    ide_term.lyn
    ide_search.lyn
    ide_dap.lyn
    ide_agents.lyn
  end
  app.lyn --> studio.lyn
  app.lyn --> tree.lyn
  studio.lyn --> ide_db
  studio.lyn --> sql_on.lyn
```

## Why `app/` looks busy

Each `ide_*.lyn` (+ optional `ide_*/`) **mirrors one archive Rust crate** (`ide-git`, `ide-db`, …) so the migration FILEMAP stays 1:1 with [`archive/rust-v1/`](../../archive/rust-v1/). That is intentional scaffolding — **not** the long-term product layout.

- **Use daily:** root Studio facades + `ide_db/**`
- **Do not deepen:** Code/SSH crates (`ide_git`, `ide_lsp`, …)
- **Cleanup later:** collapse stubs + drop the `lyn/apps/zap` mirror once cutover is permanent

See [FILEMAP.md](../FILEMAP.md) · [RUST_ARCHIVE.md](../RUST_ARCHIVE.md).

## Run path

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
