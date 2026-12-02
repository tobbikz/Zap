# History note

**v1 Rust Studio** lives under [`archive/rust-v1/`](archive/rust-v1/) (~60k LOC reference).

**Canonical Zap is Lyn:** `app/**/*.lyn` + thin host `crates/zap` (registers `zap-host` from Lyn).

```bash
cargo run -p zap
# or
cargo run -p zap -- --check app/main.lyn
```

Shared config: `~/.config/zap/datasources.toml`.
