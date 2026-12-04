# 1929 GAME ST. — THE UNDERWORLD

Clean Godot 4.7.2 foundation for **1929 GAME ST.** (world identity: **THE UNDERWORLD**), an authoritative-server online open-world RPGMMO launching with **2 official shards** (`shard_01`, `shard_02`; 100 players/shard target, each hosting both **Oakland** and **Chicago**) backed by a centralized **Authentication and Persistence Gateway** (single-writer SQLite in WAL `FULL` mode) and low-spec Compatibility renderer support.

## Environment & Status

- **Engine:** Godot `4.7.2.stable` (`gl_compatibility` renderer)
- **Stage Status:** Phase 2 Stage 3 implemented (Gateway + Oakland + Chicago standalone OS processes, TCP auth/lobby/join-ticket flow, authoritative spawn delivery, bidirectional intra-shard transfer, crash/restart recovery).
- **Godot Binary Default:** `C:\Users\shatt\OneDrive\Desktop\Godot_v4.7.2-stable_win64.exe` (override with `$env:GODOT_BIN`)

## Directory Structure

- `scenes/boot/` — Minimal bootstrap entry scene (`main.tscn`)
- `scenes/ui/` — Client UI scenes (auth, character creation, HUD) *(reserved for Phase 3)*
- `scenes/world/` — Launch city and interior scenes (Oakland, Chicago) *(reserved for Phase 3/4)*
- `scripts/autoload/` — Minimal global runtime services *(reserved)*
- `scripts/client/` — Client connectors (`gateway_lobby_client.gd`, `city_entry_client.gd`) with zero SQLite/secret access
- `scripts/server/` — Authoritative Gateway (`scripts/server/gateway/`) and City simulation processes (`scripts/server/city/`, `oakland_city_node.gd`, `chicago_city_node.gd`, `city_main.gd`)
- `scripts/shared/` — Typed protocols & contracts (`gateway_protocol.gd`, `gateway_interface.gd`, `city_entry_protocol.gd`, `city_spawn_contract.gd`, `world_topology.gd`)
- `scripts/systems/` — Domain systems (careers, missions, side hustles, Influence Engine, NPCs, economy) *(reserved)*
- `data/` & `assets/` — Declarative data & low-spec Compatibility assets *(reserved)*
- `addons/` — Native SQLite GDExtension (`godot-sqlite` v4.9, Windows & Linux x86_64)
- `tests/` — Headless unit, contract, TCP, multi-process OS integration (`suite_multiprocess_integration.gd`), and capacity suites (`suite_shard_capacity_validation.gd`)
- `tools/` — Headless validation, dev cluster launcher, process utilities, and Stage 3 integration runner
- `docs/` — Architecture specification and Phase 2 docs (`docs/ARCHITECTURE_PROPOSAL.md`)

---

## Development Multi-Process Startup (PowerShell — Development Testing Only)

> **Security Note:** The commands below are for **local development testing only** (`127.0.0.1`). Production deployment requires TLS/VPN transport encryption, external secret-manager secret injection (`--gateway-secret-file` / `--city-secret-file` or systemd/container env), firewall isolation of internal ports, tuned password-hash cost (`--gateway-pbkdf2-iters`), and off-host DB backup shipping. Client scripts never contain server secrets.

### Option A: Copy-Ready Manual Cluster (3 Terminals)

Set one shared internal secret in each terminal (or use `--gateway-secret-file` / `--city-secret-file` pointing outside Git/OneDrive):

```powershell
# Shared setup in each PowerShell terminal (replace with your own local dev secret)
$Godot = "C:\Users\shatt\OneDrive\Desktop\Godot_v4.7.2-stable_win64.exe"
$Root  = "C:\Users\shatt\OneDrive\Desktop\1929_game_st_phase1"
$env:UNDERWORLD_GATEWAY_SECRET = "local_dev_only_replace_me"
```

**Terminal 1 — Start Centralized Gateway (`127.0.0.1:7100`):**

```powershell
& $Godot --headless --path $Root --script res://scripts/server/gateway/gateway_main.gd -- `
  --gateway-host=127.0.0.1 --gateway-port=7100 `
  --shutdown-file="$env:LOCALAPPDATA\UnderworldDevCtrl\gw.stop"
```

**Terminal 2 — Start `shard_01` Oakland Node (`127.0.0.1:7110`):**

```powershell
& $Godot --headless --path $Root --script res://scripts/server/city/city_main.gd -- `
  --shard-id=shard_01 --city-id=oakland `
  --city-host=127.0.0.1 --city-port=7110 `
  --gateway-host=127.0.0.1 --gateway-port=7100 `
  --shutdown-file="$env:LOCALAPPDATA\UnderworldDevCtrl\oakland.stop"
```

**Terminal 3 — Start `shard_01` Chicago Node (`127.0.0.1:7120`):**

```powershell
& $Godot --headless --path $Root --script res://scripts/server/city/city_main.gd -- `
  --shard-id=shard_01 --city-id=chicago `
  --city-host=127.0.0.1 --city-port=7120 `
  --gateway-host=127.0.0.1 --gateway-port=7100 `
  --shutdown-file="$env:LOCALAPPDATA\UnderworldDevCtrl\chicago.stop"
```

**Graceful Shutdown (any running terminal or script):**

```powershell
New-Item -ItemType Directory -Path "$env:LOCALAPPDATA\UnderworldDevCtrl" -Force | Out-Null
"stop" | Out-File "$env:LOCALAPPDATA\UnderworldDevCtrl\chicago.stop" -Encoding ASCII
"stop" | Out-File "$env:LOCALAPPDATA\UnderworldDevCtrl\oakland.stop" -Encoding ASCII
"stop" | Out-File "$env:LOCALAPPDATA\UnderworldDevCtrl\gw.stop"      -Encoding ASCII
```

### Option B: Single-Command Development Cluster

```powershell
powershell -ExecutionPolicy Bypass -File .\tools\start_dev_cluster.ps1
```

Starts Gateway (`7100`), Oakland (`7110`), and Chicago (`7120`) with an ephemeral per-run secret file outside the repo and shuts all 3 down cleanly when you press Enter.

---

## Configuration & Port Summary

| Component | Key CLI Flags | Default Value |
| :--- | :--- | :--- |
| Gateway | `--gateway-db-dir=`, `--gateway-host=`, `--gateway-port=`, `--gateway-secret-file=` / env `UNDERWORLD_GATEWAY_SECRET`, `--gateway-city-timeout=`, `--gateway-ticket-ttl=`, `--gateway-lease-ttl=`, `--shutdown-file=` | Host `127.0.0.1`, Port `7100`, DB `%APPDATA%/Godot/app_userdata/1929 GAME ST/gateway_data` |
| City Node | `--shard-id=` (`shard_01`\|`shard_02`), `--city-id=` (`oakland`\|`chicago`), `--city-host=`, `--city-port=`, `--gateway-host=`, `--gateway-port=`, `--city-secret-file=` / env `UNDERWORLD_GATEWAY_SECRET`, `--heartbeat-sec=`, `--reconnect-ms=`, `--shutdown-file=` | Host `127.0.0.1`, Oakland `7110`, Chicago `7120`, Shard `shard_01`, Heartbeat `5s` |

---

## Recovery Behavior Summary

- **Gateway Lock & DB:** `gateway.lock` rejects concurrent Gateway processes claiming the same `db_dir` (`ERR_GATEWAY_LOCKED`); startup verifies `PRAGMA integrity_check`, sweeps expired leases/tokens, and supports backup restoration on corruption.
- **City Disconnection / Crash:** Socket loss marks only that `(shard_id, city_id)` `DISCONNECTED`; missed heartbeats mark it `STALE`. Sibling cities remain `ONLINE`. Upon process restart (new `boot_id`), Gateway cleans active leases held by the dead city process while preserving persisted character rows and `'transferring'` state.
- **Gateway Restart Continuity:** While SQLite `WAL` (`FULL`) preserves characters and unexpired transfer tickets across Gateway restarts, running Oakland and Chicago OS processes keep client listeners open and automatically re-register (`CITY_RECONNECTED`).
- **Transfer Rollback:** `characters.current_city_id` changes only when the destination claims the transfer ticket; aborted or expired transfers roll back to the source city (`MSG_ABORT_CITY_TRANSFER` / `MSG_RECOVER_TRANSFER` / TTL sweep) without duplicate sessions.

---

## Validation & Multi-Process Test Commands

**1. Headless Syntax Check + All Core Suites (13 suites):**

```powershell
powershell -ExecutionPolicy Bypass -File .\tools\validate_headless.ps1
```

**2. Complete Stage 3 Multi-Process + Capacity Integration Runner:**

```powershell
powershell -ExecutionPolicy Bypass -File .\tools\run_stage3_integration.ps1
```

This runs `validate_headless.ps1`, executes [suite_multiprocess_integration.gd](file:///C:/Users/shatt/OneDrive/Desktop/1929_game_st_phase1/tests/suite_multiprocess_integration.gd) across separate OS Godot processes, executes [suite_shard_capacity_validation.gd](file:///C:/Users/shatt/OneDrive/Desktop/1929_game_st_phase1/tests/suite_shard_capacity_validation.gd), verifies the Compatibility renderer boot check (`--path --quit`), and cleans up any child processes automatically.

---

## Known Limitations

- Capacity testing covers **10 real OS-process TCP clients** plus **100 simulated concurrent sessions** (proving the shared 100-player official shard cap across Oakland + Chicago and measuring SQLite `SYNC_FULL` latency); a sustained 100-bot real-socket load soak awaits Phase 3/4 networking/simulation ticks.
- Phase 3 client UI, 3D Oakland/Chicago worlds, and real-time movement replication have not started.
