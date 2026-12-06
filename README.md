# Zap

**Lyn app** — keyboard-first Database Studio for DBAs and data engineers.

Product code: [`app/`](app/) (`*.lyn`). Runtime: [Lyn](https://github.com/tobbikz/lyn) (`lync` + `lyn-tui`). Rust v1 IDE → [`archive/rust-v1/`](archive/rust-v1/).

[![License](https://img.shields.io/badge/license-Apache%202.0-blue.svg)](LICENSE)

**v2.0.0** · Lyn · Postgres · MySQL · MSSQL · SQLite · DuckDB · ClickHouse · Redis · Mongo · Snowflake · BigQuery · Elasticsearch · Trino

---

## Run (Lyn — not Cargo Zap)

```bash
cd ~/Projects/lyn
cargo build -p lync
./target/debug/lync --run apps/zap/main.lyn
```

Dump:

```bash
LYN_TUI=dump ./target/debug/lync --run apps/zap/main.lyn
```

Full contract: [`app/README.md`](app/README.md) · architecture (mermaid): [`app/docs/ARCHITECTURE.md`](app/docs/ARCHITECTURE.md) · file map: [`app/FILEMAP.md`](app/FILEMAP.md).

---

<p align="center">
  <img src="docs/assets/hero-results-hover.png" alt="Zap Results grid" width="920" />
</p>

<p align="center"><em>Explorer · Structure · Console · Results — keyboard-first, terminal-native.</em></p>

---

## Why Zap

| | **Zap** | Typical desktop IDE |
|--|--|--|
| Latency | Instant TUI; SSH-friendly | Heavy GUI |
| Input | Keyboard-first | Mouse + menus |
| Footprint | Lyn binary + `.lyn` app | Multi-GB IDE |
| Remote | Same UX on bastion | RDP / tunnels |

**Honest take:** DataGrip is excellent. For day-to-day bastion work — inspect, filter, edit, EXPLAIN, export — Zap stays open. No splash. No wizard.

## Config

`~/.config/zap/datasources.toml`

## License

Apache-2.0 · [Releases](https://github.com/tobbikz/zap/releases)
