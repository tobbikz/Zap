# Zap

**Lyn app** — keyboard-first Database Studio.

Product: [`app/`](app/) (`*.lyn`). Runtime: [Lyn](https://github.com/tobbikz/lyn) (`lync` + `lyn-tui`).

[![License](https://img.shields.io/badge/license-Apache%202.0-blue.svg)](LICENSE)

**v2.0.0**

---

## Run

```bash
cd ~/Projects/lyn
cargo build -p lync
./target/debug/lync --run apps/zap/main.lyn
```

Full docs (architecture, keys, layout): **[`app/README.md`](app/README.md)** — the only markdown under `app/`.

---

<p align="center">
  <img src="docs/assets/hero-results-hover.png" alt="Zap Results grid" width="920" />
</p>

## Config

`~/.config/zap/datasources.toml`

## License

Apache-2.0 · [Releases](https://github.com/tobbikz/zap/releases)
