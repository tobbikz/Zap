# History note

**v1 Rust Studio** lives under [`archive/rust-v1/`](archive/rust-v1/) (~60k LOC reference).

**Canonical Zap is Lyn:** `app/**/*.lyn` + thin launcher `crates/zap` (`ensure_os_kit` — no `zap-host`).

```bash
cargo run -p zap
# or
cargo run -p zap -- --check
```

Shared config: `~/.config/zap/datasources.toml`.
