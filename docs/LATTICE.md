# Zap → Lattice

**Direction:** Zap (client) · Lattice / Lyn-DB (server).

## Wire

| Path | Role |
|------|------|
| `lattice intent` / `tools/intent.py` | JSONL INTENT (`chat.ping`, `zap.sql`, `zap.bind`, …) |
| `lattice daemon --port 17540` | TCP JSONL INTENT server |
| `tools/zap_bridge.py` | Zap `sql_on` helper → INTENT → pipe/TSV grid |
| Zap `sql_on.lattice` | Driver `lattice` / `lyn-db` |

## Datasource example

```toml
[[sources]]
id = "lattice-local"
name = "Lattice"
driver = "lattice"
host = "127.0.0.1"
port = 17540
database = "/tmp/lattice_db"   # LAT_HOME
user = ""
password = ""
```

`database` is the Lattice `LAT_HOME` path. SQL runs through INTENT (`zap.sql`).

## Smoke

```bash
./scripts/test_lattice_intent.sh
```
