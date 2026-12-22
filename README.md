# Zap

Database studio written in [Lyn](https://github.com/tobbikz/lyn). It draws its own interface.

```bash
curl -fsSL https://raw.githubusercontent.com/tobbikz/Lyn/main/install.sh | bash   # Lyn
git clone https://github.com/tobbikz/zap.git && cd zap
lyn --eval studio/start.lyn
```

Linux for now. Windows and macOS wait for the same step in Lyn.

| | |
|--|--|
| The app | [`studio/`](studio/), and [what each file does](studio/README.md) |
| What is done and what is not | [`studio/MIGRATION.md`](studio/MIGRATION.md) |
| Lattice, our database | [`docs/LATTICE.md`](docs/LATTICE.md) |
| What is not Lyn yet | `lyn --eval studio/only_lyn.lyn` |

## Check it

```bash
lyn --eval studio/selftest.lyn           # logic
ZAP_ROOT=$PWD lyn --eval studio/selftest_db.lyn        # connections, grid, history, search
lyn --eval studio/selftest_engines.lyn   # Redis, MongoDB, HTTP databases
ZAP_ROOT=$PWD lyn --eval studio/selftest_bridge.lyn    # sessions: language servers, debuggers, terminals, SQL
lyn --eval studio/only_lyn.lyn           # only Lyn; the debt may only get shorter

# with real databases of this computer (no root, no containers)
lyn --eval studio/lab.lyn up             # PostgreSQL, MySQL, ClickHouse, Redis, MongoDB: those that are installed
lyn --eval studio/lab.lyn get ch duckdb mongo       # bring the ones that are not
lyn --eval studio/e2e.lyn                # explorer, SQL that Zap writes, cancelling, dumping, transactions
lyn --eval studio/e2e_tls.lyn            # certificates, both sides
lyn --eval studio/smoke.lyn              # the whole app without a window
```

Passwords of saved connections are kept in plain text in `~/.config/zap-studio/connections` (mode 0600).

## License

Apache-2.0
