# Zap → Lattice

**Direction:** Zap (client) · Lattice / Lyn-DB (server).

## Wire

| Path | Role |
|------|------|
| `lattice intent` / `tools/intent.py` | JSONL INTENT (`chat.ping`, `zap.sql`, `zap.bind`, …) |
| `lattice daemon --port 17540` | TCP JSONL INTENT server |
| `tools/zap_bridge.py` | Zap `sql_on` helper → INTENT → pipe/TSV grid |
| `studio/lattice.sh` | Driver `lattice` |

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

## Studio

It talks **TCP** to `latticed`:

```bash
python3 ~/Projects/Lyn-DB/tools/latticed.py --port 17540
python3 ~/Projects/Lyn-DB/tools/intent_tcp_client.py --kind chat.ping
lyn --eval ~/Projects/zap/studio/start.lyn
```

See [DESKTOP.md](DESKTOP.md).
