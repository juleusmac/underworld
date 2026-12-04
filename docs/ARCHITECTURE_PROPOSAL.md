# 1929 GAME ST. — Locked Architecture Specification (Option A)

**Project Name:** 1929 GAME ST.  
**World Identity:** THE UNDERWORLD  
**Engine:** Godot 4.7.2 (`gl_compatibility` renderer)  
**Status:** Phase 2 Stage 3 Complete — Standalone Gateway, Oakland & Chicago Processes Verified  
**Launch Scale:** 2 Official Shards (`shard_01`, `shard_02`; 100 concurrent players per official shard target)  
**Cities per Official Shard:** Oakland and Chicago *(both exist within every official shard)*  

---

## 1. Design Preservation & Scope Guardrails

All previously approved game design decisions remain authoritative, including the career system, missions, side hustles, **Influence Engine** (preserved unchanged), NPC relationships, city progression, server-authoritative economy, multiplayer, and persistence rules.

- **Data-Driven Career Definitions:** Career definitions live in declarative data (`data/`). Undecided career ranks are **not** invented, inferred, or hardcoded.
- **Stage-Gated Delivery:** Implementation proceeds in small, tested, user-approved stages, keeping an early **playable 3D Oakland city block prototype** (log in, spawn in Oakland, control character, walk around an actual 3D block) as a top milestone priority as soon as the Stage 2–3 foundation safely supports it.

---

## 2. Locked Option A Topology (Dual-City-Per-Shard + Centralized Gateway)

```text
                       +----------------------------------------+
                       |   Client (Godot 4.7.2 Compatibility)   |
                       +-------------------+--------------------+
                          | 1. Auth & Join |            | 2. Real-time Gameplay
                          |    Ticket Req  |            |    (ENet, Auth Token)
                          v                |            v
+--------------------------------------+   |   +------------------------------------+
| Centralized Auth & Persistence       |   |   | Official Shard N (100-player cap)  |
| Gateway (Headless Authoritative)     |   |   |                                    |
|                                      |   |   |  +------------------------------+  |
| - Account Auth & Password Hashing    |<--+---+--+  Oakland Simulation Process  |  |
| - Character Creation & Persistence   | Defined|  +------------------------------+  |
| - Session Locking & Anti-Dup Login   | City-to|                                    |
| - Serialized Single-Writer SQLite    | Gateway|  +------------------------------+  |
| - Atomic Economy/Travel Transactions |  IPC/  |  |  Chicago Simulation Process  |  |
| - Migrations, Backups & Recovery     |  RPC   |  +------------------------------+  |
+-------------------+------------------+   |   +------------------------------------+
                    |
                    v (Single Writer Only — WAL Mode)
         [ Local SQLite DB + Backups ]
         (Stored outside OneDrive sync)
```

### Core Structural Rules

1. **Official Shards Are Complete Dual-City Worlds:**
   - Launch starts with **2 official shards** (`shard_01`, `shard_02`), each targeting **100 concurrent players**, with topology built to add future official shards cleanly.
   - **Both Oakland and Chicago exist inside every official shard.** They are not split into separate Oakland-only vs. Chicago-only regional shards.
   - Each official shard operates dedicated simulation processes for **Oakland** and **Chicago**, scoped to that shard (`shard_id` + `city_id`).
2. **Code Separation in Single Godot 4.7.2 Project:**
   - `scripts/shared/`: Typed protocol messages, schemas, constants, and deterministic shared validation rules. No UI, rendering, or SQLite driver dependencies.
   - `scripts/server/`: Authoritative Gateway services, SQLite single-writer persistence engine, city simulation server loops, and authority/anti-cheat checks.
   - `scripts/client/`: Compatibility-rendered 3D presentation, input capture, camera, interpolation, and UI controllers. Zero authority over balances, items, progression, or locks.
   - `scripts/systems/`: Modular domain boundaries (careers, missions, side hustles, Influence Engine, NPCs, economy, city progression) bound cleanly to server-authoritative state.

---

## 3. Centralized SQLite Single-Writer Architecture

The **Authentication and Persistence Gateway** is the **sole process** permitted to open, read/write, migrate, back up, or recover the SQLite database. City simulation processes **never** open SQLite directly and have zero competing database writes.

### Persistence & Safeguard Guarantees

1. **Single-Writer Serialization:**
   - All database mutations execute sequentially through one serialized write queue/connection owned by the Gateway (`journal_mode=WAL`, `foreign_keys=ON`, explicit `busy_timeout`, `synchronous=NORMAL` or `FULL` per durability tier).
   - Runtime `.db`, `-wal`, `-shm`, and backup files live in a **local non-OneDrive directory** (configurable via Gateway CLI/env, defaulting outside synced repo folders) to prevent cloud-sync locking or corruption.
2. **Atomic Transactions:**
   - Account creation, character creation, economy/ledger adjustments, inventory changes, and Oakland <-> Chicago travel handoffs execute inside explicit `BEGIN IMMEDIATE ... COMMIT` / `ROLLBACK` SQLite transactions with idempotency keys (`request_id`) to prevent duplicate execution on retries.
3. **Numbered Forward-Only Schema Migrations:**
   - `schema_migrations` table tracks applied versions sequentially.
   - Startup executes pending migrations atomically inside transactions after taking a pre-migration backup snapshot.
4. **Backups & Recovery:**
   - Automated online snapshot backups (SQLite `VACUUM INTO` / safe backup command) written to a rotating backup directory before migrations, on scheduled intervals, and on graceful shutdown.
   - Startup runs `PRAGMA integrity_check` verification; if corrupted, recovery tooling supports restoring from the latest verified backup snapshot.
   - Startup/heartbeat sweep clears orphaned active session leases from crashed city processes so players are never permanently locked out.
5. **Account Auth, Character Persistence & Session Locking:**
   - Salted strong password hashing on registration/login.
   - Character profiles hold global persistent data (identity, stats, wallet/ledger, assets, career state, Influence Engine metrics, NPC relationships) plus shard/city binding and city-scoped progression (Oakland vs. Chicago within the character's official shard).
   - **Exclusive Session Locking:** A character holds at most one active session lease `(shard_id, city_id, lease_id)` at any instant. Duplicate logins are rejected (or cleanly arbitrated only under strict Gateway lease takeover policy) so a character cannot run simultaneously in two shards or in both Oakland and Chicago.

---

## 4. Clearly Defined City-to-Gateway Communication Interface

City simulation processes (Oakland and Chicago per official shard) communicate with the centralized Gateway solely through a typed, versioned internal RPC/IPC contract (`scripts/shared/gateway_protocol.gd` in Stage 3), authenticated with a shared internal server secret over loopback or private network.

### Required Message & Contract Families

Every message carries a typed envelope: `protocol_version`, `request_id` (UUID/monotonic idempotency key), `shard_id`, `city_id` (`"oakland"` or `"chicago"`), and timestamp.

| Message Flow | Direction | Responsibility & Guarantees |
| :--- | :--- | :--- |
| `register_city_node` / `heartbeat` | City -> Gateway | Registers `(shard_id, city_id, listen_host, listen_port, player_cap=100)` and renews process liveness lease; missed heartbeats trigger Gateway lease recovery. |
| `auth_login` / `auth_register` | Client -> Gateway | Validates credentials, returns short-lived account session token (no DB access by client or city). |
| `list_characters` / `create_character` | Client -> Gateway | Lists characters or creates a new character bound to an official shard and valid starting city (`oakland` or `chicago`). |
| `request_join_ticket` | Client -> Gateway | Verifies account session, checks character is not already locked elsewhere, reserves shard capacity (`<= 100` players across the official shard), issues single-use join ticket + target city endpoint. |
| `claim_join_ticket` | City -> Gateway | City verifies incoming client's join ticket; Gateway atomically binds exclusive lease `(character_id, shard_id, city_id, lease_id)` and returns authoritative character state snapshot. |
| `commit_character_state` | City -> Gateway | Periodic and event-driven transactional checkpoint (position/city state + idempotent ledger/progression deltas); Gateway validates active `lease_id` before committing. |
| `begin_city_transfer` / `complete_city_transfer` | Source City -> Gateway -> Target City | Coordinates Oakland <-> Chicago travel **within the same official shard**: source flushes final state, Gateway atomically transfers lease from `source_city` to `target_city` and issues a transfer ticket for the target city process. |
| `release_session_lease` | City -> Gateway | Final state flush + lease release on graceful player disconnect. |

---

## 5. Low-Spec Hardware & Compatibility Standards

- **Renderer:** `gl_compatibility` across desktop and mobile targets (`OpenGL 3.3` / ANGLE fallback).
- **100-Player Shard Optimization:** Fixed server tick (e.g., 20 Hz), spatial interest filtering so clients only receive nearby entities, lightweight `1280x720` scalable UI (`canvas_items` / `expand`), and strict draw-call/shadow budgets on client scenes.

---

## 6. Stage-Gated Phase 2+ Execution Roadmap

| Phase / Stage | Deliverable | Gate Criteria |
| :--- | :--- | :--- |
| **Phase 1** | Foundation Audit & Setup | Approved (`dc0e193`) |
| **Phase 2 — Stage 1** | **Docs Lock** | Approved (`ab60776`) — Option A + dual-city-per-shard + Gateway specification locked |
| **Phase 2 — Stage 2** | **SQLite & Gateway Spine** | Approved (`97095b7`) — godot-sqlite `v4.9` WAL (`FULL`), migrations, serialized single-writer queue, backups/recovery, PBKDF2 auth, characters, session locking |
| **Phase 2 — Stage 3** | **City-to-Gateway & Multi-Process Interface** | Typed `scripts/shared/` & `CityEntryProtocol` contracts, standalone OS `gateway_main.gd` + `city_main.gd` (Oakland & Chicago), join tickets, bidirectional intra-shard transfers, crash/restart recovery |
| **Phase 3 (Next)** | **First Playable Oakland 3D Prototype** | Client Auth/Lobby UI + real-time movement channel spawning into an authoritative **3D Oakland city block** under Compatibility renderer |
| **Phase 4+** | **3D Chicago & Core Gameplay Systems** | 3D Chicago block, in-world transit triggers, data-driven careers, missions, side hustles, Influence Engine, NPC relationships, city progression |

---

## 7. Multi-Process Deployment, Configuration & Recovery Semantics

### Process Layout & Default Ports

| Process | Entrypoint | Default Bind | Notes |
| :--- | :--- | :--- | :--- |
| **Central Gateway** | `res://scripts/server/gateway/gateway_main.gd` | `127.0.0.1:7100` | Sole owner of `gateway.db` (`%APPDATA%/Godot/app_userdata/1929 GAME ST/gateway_data` by default, outside OneDrive sync). Protected by OS `gateway.lock`. |
| **Oakland Node** | `res://scripts/server/city/city_main.gd` (`--city-id=oakland`) | `127.0.0.1:7110` (`shard_01`) | Instantiates `OaklandCityNode` (extends `CitySimulationNode`). Zero SQLite access. |
| **Chicago Node** | `res://scripts/server/city/city_main.gd` (`--city-id=chicago`) | `127.0.0.1:7120` (`shard_01`) | Instantiates `ChicagoCityNode` (extends `CitySimulationNode`). Zero SQLite access. |

Secondary shard example (`shard_02`): assign dedicated ports such as `7210` (Oakland) and `7220` (Chicago), still pointing `--gateway-host` / `--gateway-port` at the centralized Gateway.

### Configuration & Secret Handling

- **Development Secrets:** Never hardcoded in client scripts (`GatewayLobbyClient`, `CityEntryClient`) or city source files. Supplied via environment variable `UNDERWORLD_GATEWAY_SECRET` (or custom `--gateway-secret-env=` / `--city-secret-env=`), local secret file (`--gateway-secret-file=` / `--city-secret-file=` outside version control), or ephemeral per-session dev tokens generated by `tools/start_dev_cluster.ps1`.
- **Production Requirements (Not Active in Local Dev):**
  - Terminate TLS / mTLS or private WireGuard/VPC encryption in front of Gateway and internal City-to-Gateway TCP links (local dev uses plaintext loopback TCP on `127.0.0.1`).
  - Supply secrets exclusively from a secrets manager / root-restricted secret file (never plaintext CLI args visible in process listings).
  - Run `GatewayConfig` with high `pbkdf2_iterations` (default `10000`, tunable higher for production CPUs), firewall internal ports so clients cannot connect to internal admin endpoints, and ship rotating backups off-host.

### Shutdown & Deterministic Failure Recovery

1. **Graceful Shutdown (`--shutdown-file=<path>`):**
   - **City Process:** `CitySimulationNode.shutdown()` checkpoints poses, releases every active Gateway session lease cleanly, stops client TCP listening, and unregisters `(shard_id, city_id)` from Gateway before exiting (`CITY_STOPPED clean=true`).
   - **Gateway Process:** Drains pending write queue, writes optional WAL-safe shutdown backup, runs `PRAGMA wal_checkpoint(TRUNCATE)`, closes SQLite, and removes `gateway.lock` (`GATEWAY_STOPPED clean=true`).
2. **City Crash / Disconnect Recovery:**
   - Abrupt city socket loss marks only that `(shard_id, city_id)` `DISCONNECTED`; the sibling city in the same shard remains `ONLINE` with active players untouched.
   - When a restarted OS city process registers with a new `boot_id`, Gateway clears stale `'active'` leases belonging to the dead instance while keeping `'transferring'` leases intact.
   - Missed heartbeats transition a node to `STALE` (not `ONLINE`), blocking new player ticket assignments until clean re-registration.
3. **Transfer Failure Recovery (`Oakland <-> Chicago`):**
   - `characters.current_city_id` stays on `from_city_id` until the destination city claims the single-use `'transferring'` ticket.
   - Offline destination before claim fails atomically (`ERR_CITY_UNAVAILABLE`) with source active session intact.
   - Destination drop during handoff supports immediate source-city rollback (`MSG_ABORT_CITY_TRANSFER` -> `abort_transfer()`) or authenticated Gateway cleanup (`MSG_RECOVER_TRANSFER` -> `recover_transfer()`), plus automatic TTL sweep (`tick_maintenance()` / `poll_network()`).
4. **Gateway Restart During Active Operation:**
   - SQLite `WAL` (`synchronous=FULL`) preserves characters, wallets, ledgers, and unexpired `'transferring'` leases across Gateway restarts.
   - Running Oakland and Chicago processes retain their client listeners and automatically detect Gateway loss and re-register (`CITY_RECONNECTED`).

---

## 8. Stage 3 Validation Status, Capacity Scope & Known Limitations

- **Verified Multi-Process Scope:** Gateway, Oakland, and Chicago operate as separate Godot 4.7.2 OS processes communicating over length-prefixed JSON TCP frames, covering bidirectional `Oakland <-> Chicago` transfers, OS process kills (`OS.kill`), graceful `--shutdown-file` exits, Gateway restarts mid-transfer, stale heartbeat transitions, and duplicate lock/registration rejection.
- **Capacity Validation Scope vs. Production Soak:**
  - Verified hard `100`-player-per-official-shard cap enforcement (`55` Oakland + `45` Chicago simulated sessions blocking `#101` with `ERR_SHARD_FULL` while allowing `shard_02`) plus a `10`-client concurrent OS-process live TCP burst.
  - **Limitation:** Full `100`-bot sustained real-socket production load/soak testing is deferred to **Phase 3/4** once real-time `ENet`/movement replication ticks exist. Planned follow-up: headless multi-client bot driver ramping `0 -> 100` concurrent clients over `30+` minutes per shard while sampling CPU, RSS, Gateway SQLite queue depth, and movement packet jitter.
- **Other Deferred Work:** Visual UI scenes (`scenes/ui/`), 3D Oakland/Chicago world scenes (`scenes/world/`), continuous movement/combat replication, and inter-shard or horizontal multi-host scaling remain out of scope for Phase 2 Stage 3.
