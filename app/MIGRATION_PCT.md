# Zap → Lyn migration % (honest)

**DoD:** Database IDE in **pure `.lyn`** + parity with [github.com/tobbikz/zap](https://github.com/tobbikz/zap) DB product — **then delete `zap-host`**. [`PARITY_1TO1.md`](PARITY_1TO1.md)  
**OOS:** Neovim/Code, SSH/RDP, term/agents/lsp/dap.

| Bar | Status |
|-----|--------|
| A Dogfood PG | **met** (shim) |
| B Studio 1:1 | **met** (shim) |
| D Engine / Admin | **in progress** |
| **E Host exit** | **not met** — dump/restore + compare Admin flow in Lyn; engine still host `db_schema_diff`; `db`/`tree` next |
| **DB GitHub parity** | **not met** until E |

Do **not** grow product logic in `zap-host`.
