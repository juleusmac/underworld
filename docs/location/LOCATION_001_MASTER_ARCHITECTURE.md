# LOCATION-001 MASTER ARCHITECTURE

**Status:** Proposed design documentation (pending owner approval)
**Career scope:** Pimp (career 1 of 8)
**Branch/commit:** `kilo/location-001` @ `e348dcb`

## 1. Purpose

LOCATION-001 defines the location-driven career foundation for **1929 GAME ST. — THE UNDERWORLD**. The first career delivered is **Pimp**. All location, NPC, objective, schedule, relationship, interior, and multiplayer systems for LOCATION-001 are designed so they can be reused by the remaining seven careers without duplicating the underlying objective system.

This document is the master index and architectural summary for the ten LOCATION-001 design documents.

## 2. Design constraints (established)

- **No production gameplay code** in this assignment. Documentation only.
- **No changes to** `data/npcs/npc_builder.gd` or any other runtime script.
- **No changes to** Neon graphics, Blender, GLB, terrain, materials, lighting, or shaders.
- **No changes to** Hydro geography or road layouts.
- **No changes to** Godot renderer or physics settings.
- All Pimp interactions must remain **adult, voluntary, consensual, and non-explicit**.
- No trafficking, coercion, forced recruitment, or underage characters.
- Pimp career is completed first; the next career begins only after owner approval.

## 3. Document map

| # | Document | Scope |
|---|----------|-------|
| 1 | `LOCATION_001_MASTER_ARCHITECTURE.md` | This document — master index and constraints |
| 2 | `PIMP_001_LOCATION_DIRECTORY.md` | Pimp location directory (IDs, districts, types, purposes, access) |
| 3 | `PIMP_001_NPC_DIRECTORY.md` | Pimp NPC directory (categories, roles, locations, attributes) |
| 4 | `PIMP_001_NPC_SCHEDULES_AND_RELATIONSHIPS.md` | NPC schedules, trust/reputation gates, relationship consequences |
| 5 | `PIMP_001_INTERIOR_REQUIREMENTS.md` | Interior scenes: entry/exit, access, rooms, NPC placement, security |
| 6 | `PIMP_001_OBJECTIVE_CATALOG.md` | Pimp objectives: recruitment, crew management, clients, business |
| 7 | `SHARED_OBJECTIVE_FRAMEWORK.md` | Reusable objective families shared across all 8 careers |
| 8 | `SHARED_LOCATION_AND_NPC_REGISTRY.md` | Master registry preventing duplicate locations/NPCs across careers |
| 9 | `LOCATION_001_MULTIPLAYER_AND_PERFORMANCE.md` | 100 players/shard design: persistence, replication, simulation distance |
| 10 | `LOCATION_001_OWNER_DECISIONS_REQUIRED.md` | Decisions pending owner approval |
| 11 | `PIMP_001_NPC_ROSTER_PROPOSAL.md` | Proposed NPC roster entries and `NpcRoster` data schema |

## 4. Established technical context

Source: `README.md` and the audited repository state at `e348dcb`.

- **Engine:** Godot 4.7.2 stable, `gl_compatibility` renderer.
- **Server model:** Authoritative server. Two official shards (`shard_01`, `shard_02`), 100 players/shard target, each hosting Oakland and Chicago.
- **Persistence:** Centralized Authentication and Persistence Gateway; single-writer SQLite in WAL `FULL` mode.
- **Reserved directories:** `scripts/systems/` (careers, missions, NPCs, economy) and `data/` (declarative data) are reserved for this work.
- **Existing dependency:** `data/npcs/npc_builder.gd` references `NpcRoster.NPCS`. `data/npcs/npc_roster.gd` does not exist (broken dependency). This assignment documents the proposed roster; it does not implement it.
- **Reference architecture:** `data/vehicles/vehicle_roster.gd` (`class_name VehicleRoster`, extends `RefCounted`, `const VEHICLES: Dictionary`) is the established roster/builder convention the NPC roster should mirror.

## 5. Architecture principles

1. **One objective framework, many careers.** `SHARED_OBJECTIVE_FRAMEWORK.md` defines reusable families (relationship/networking, negotiation/contracts, investigation/info gathering, business/management, contact/recruitment). Each career supplies its own skills, reputation, dialogue, rewards, and failures. No eight separate copies.
2. **Locations are career-agnostic venues.** A club, hotel, restaurant, apartment, or gathering place supports different interactions depending on the player's career, skills, reputation, and relationships (`SHARED_LOCATION_AND_NPC_REGISTRY.md`).
3. **Persistent vs. ambient NPCs.** Important NPCs are persistent and server-authoritative; ambient NPCs are lightweight, non-persistent, and simulated only near players.
4. **Schedule-driven activation.** NPCs appear at locations according to time-of-day/weekday schedules; off-schedule NPCs are not simulated.
5. **Server-authoritative interactions.** Recruitment, relationship changes, and objective state are resolved on the server; clients receive replication only.
6. **No duplicate world NPCs.** Recruitment ownership and duplicate prevention ensure one server-owned instance of each world NPC; players cannot each spawn their own copy.

## 6. Data flow (documentation only)

```
Player approach -> Server validates eligibility (career, skill, reputation,
relationship, schedule, location) -> Objective offered -> Player negotiates ->
Server records outcome (accept/decline/time/leave) -> Replication to clients.
```

## 7. Status

All ten LOCATION-001 documents were previously four-line placeholders. This revision completes them. The `PIMP_001_NPC_ROSTER_PROPOSAL.md` is new. Everything herein is **proposed pending owner approval** unless marked established.
