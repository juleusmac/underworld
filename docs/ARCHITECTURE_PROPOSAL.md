# 1929 GAME ST. — Phase 1 Architecture Proposal

**Project Name:** 1929 GAME ST.  
**World Identity:** THE UNDERWORLD  
**Engine:** Godot 4.7.2 (`gl_compatibility` renderer)  
**Target Scale:** 100 players per shard | Launch Cities: Oakland & Chicago  

---

## 1. Design Preservation & Scope Guardrails

This foundation starts from a clean slate with zero legacy project dependencies. All previously approved design decisions for the career system, missions, side hustles, Influence Engine, NPC relationships, city progression, economy, multiplayer, and persistence remain authoritative.

- **Undecided career ranks** are intentionally left uninvented and unimplemented; career rank definitions will be data-driven and populated only from user-approved design specifications.
- **Phase 1 contains zero gameplay code.** Implementation proceeds in small, validated, user-approved milestones.

---

## 2. Runtime & Process Topology

The repository uses a single Godot 4.7.2 project capable of running in either **Client** mode or **Authoritative Dedicated Server** mode (`--headless`):

- **`scripts/shared/`**: Pure protocol messages, validation schemas, enums, and shared constants. No UI, rendering, or database driver dependencies.
- **`scripts/server/`**: Server-only simulation loop, peer authentication guard, rate limiting, authority checks, and persistence adapters. Excluded from client trust boundaries.
- **`scripts/client/`**: Presentation, input capture, camera, prediction/interpolation, and UI controllers. Never authoritative over currency, inventory, career progression, missions, or world state.
- **`scripts/systems/`**: Modular domain logic split cleanly into server-authoritative handlers and read-only client view models.

### Recommended Multi-City & Shard Deployment Model

Because Oakland and Chicago are both launch cities sharing persistent character data while targeting up to **100 players per shard**:

1. **Authoritative City Shards (Oakland / Chicago):** Each shard runs a headless simulation tick (e.g., 20 Hz simulation / state broadcast cadence) using `ENetMultiplayerPeer` with spatial/area interest filtering so each client only receives nearby entity updates, preserving CPU and bandwidth for 100-player shards and low-spec laptops.
2. **Central SQLite Persistence Boundary:** SQLite (`journal_mode=WAL`) handles persistence. To prevent `SQLITE_BUSY` write lock contention or split-brain state when multiple city shards (Oakland + Chicago) access shared character data, all database mutations should route through a **single serialized persistence writer** (either a unified multi-world server process hosting Oakland/Chicago instances in separate scene trees/spaces, or dedicated city shard processes talking over local IPC/RPC to a single Authoritative Auth & Persistence Gateway).
   - *Decision point for Phase 2 approval:* Single multi-instance Godot server process vs. separate shard processes + local persistence gateway.

---

## 3. Core System Boundaries (Planned Phases)

### A. Account Authentication & Character Creation
- Server-side account registration and login with salted strong password hashing.
- Short-lived session token handoff between Auth/Lobby and City Shard (`Oakland` or `Chicago`).
- Server-enforced character creation rules, slot caps, and single-active-session locking (a character cannot be logged into Oakland and Chicago simultaneously).

### B. Multi-City Persistence & Travel
- Persistent tables split cleanly into:
  - **Account & Security** (credentials, bans, session audit)
  - **Global Character Profile** (identity, stats, inventory/assets, career state, Influence Engine metrics, NPC relationship standing, wallet/ledger)
  - **City-Scoped Progression** (Oakland vs. Chicago territory/heat/city progression state)
- Inter-city travel uses an atomic server handoff: flush & checkpoint character state to SQLite -> release source shard lease -> issue travel ticket -> bind target city shard.

### C. Server-Authoritative Economy & Gameplay
- **Intent-Only Networking:** Clients send action requests (`request_work_hustle`, `request_start_mission`, `request_purchase`, etc.). Server validates preconditions, cooldowns, location, and balances.
- **Transactional Economy Ledger:** Wallet/asset mutations execute inside atomic SQLite transactions with idempotency/audit entries to eliminate duplication bugs or client tampering.
- **Preserved Subsystems (Data-Driven Shells First):**
  - Career System (schemas ready for approved rank tables; no invented ranks)
  - Missions & Side Hustles
  - Influence Engine
  - NPC Relationships
  - City Progression

### D. Low-Spec Hardware & Compatibility Renderer
- Configured on `gl_compatibility` (OpenGL 3.3 / ANGLE fallback on Windows) for broad integrated-GPU laptop support.
- Strict asset/draw-call budgets, minimal real-time shadows, viewport/UI scaling (`canvas_items` / `expand` at 1280x720 base), and interest-managed network replication.

---

## 4. Phased Delivery Plan

| Phase | Milestone | Exit Criteria |
| :--- | :--- | :--- |
| **Phase 1** | **Foundation Audit & Setup** *(Current)* | Clean directory layout, `project.godot` (Compatibility), Git baseline, passing headless Godot 4.7.2 validation |
| **Phase 2** | **Persistence & Auth Spine** | SQLite integration, schema migrations, account auth + character creation tests passing headlessly |
| **Phase 3** | **Authoritative Shard Transport** | Headless server boot, ENet client handshake, token verification, basic multi-client soak test |
| **Phase 4** | **Oakland & Chicago Shared Persistence** | Spawn in Oakland/Chicago, atomic state save/load, verified cross-city character handoff |
| **Phase 5+** | **Preserved Gameplay Systems** | Economy ledger, careers (with approved rank data), missions, side hustles, Influence Engine, NPCs, city progression |
