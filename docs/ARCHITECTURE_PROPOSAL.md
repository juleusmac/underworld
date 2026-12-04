# 1929 GAME ST. — Locked Architecture Specification (Option A)

**Project Name:** 1929 GAME ST.  
**World Identity:** THE UNDERWORLD  
**Engine:** Godot 4.7.2 (`gl_compatibility` renderer)  
**Status:** Phase 2 Stage 1 — Docs Lock (Option A Approved)  
**Launch Scale:** 2 Official Shards (100 concurrent players per official shard, expandable)  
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
| **Phase 2 — Stage 1** | **Docs Lock** *(Current)* | Finalized Option A + dual-city-per-shard + Gateway specification approved |
| **Phase 2 — Stage 2** | **SQLite & Gateway Spine** | SQLite integration, migrations, single-writer queue, backups/recovery, auth, character creation, session locking + automated headless tests |
| **Phase 2 — Stage 3** | **City-to-Gateway Interface** | Typed `scripts/shared/` contract, city registration/heartbeat, join ticket claim, Oakland spawn preparation + multi-process smoke test |
| **Phase 3 (Early Visual Priority)** | **First Playable Oakland 3D Prototype** | Client logs in via Gateway, spawns into an authoritative **3D Oakland city block** under Compatibility renderer, controls character, and walks around cleanly |
| **Phase 4+** | **Chicago Integration & Core Gameplay Systems** | Chicago city process, Oakland <-> Chicago intra-shard handoff, server-authoritative economy ledger, data-driven careers, missions, side hustles, Influence Engine, NPC relationships, city progression |
