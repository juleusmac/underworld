# LOCATION-001 MASTER ARCHITECTURE

**Status:** Proposed design documentation (pending owner approval)
**Career scope:** Pimp (career 1 of 8)
**Baseline commit:** `e348dcb`
**Latest revision commit:** `6cc09de` (R3)
**Branch:** `kilo/location-001`
**Revision:** R3 — final data model corrections

## 1. Purpose

LOCATION-001 defines the location-driven career foundation for **1929 GAME ST. — THE UNDERWORLD**. The first career delivered is **Pimp**. All location, NPC, objective, schedule, relationship, interior, and multiplayer systems for LOCATION-001 are designed so they can be reused by the remaining seven careers without duplicating the underlying objective or relationship system.

This document is the master index and architectural summary for the LOCATION-001 design documents. Revision 3 corrects the NPC data model into three clearly separated layers (shared identity/appearance, shared definition, persistent runtime state), establishes one authoritative source of truth for recruitment ownership, separates shared world state from per-player relationship state, consolidates skills and potential, and documents visual-build compatibility against the actual `npc_builder.gd`.

## 2. Design constraints (established)

- **No production gameplay code** in this assignment. Documentation only.
- **No changes to** `data/npcs/npc_builder.gd` or any other runtime script.
- **No changes to** Ziva, Neon, or Hydro files. No graphics, Blender, GLB, terrain, materials, lighting, or shader changes. No geography or road layout changes. No Godot renderer or physics changes.
- **No changes to** Git history. No merges, resets, cleanup, deletion, or history rewriting.
- All Pimp interactions must remain **adult, voluntary, consensual, and non-explicit**.
- No trafficking, coercion, forced recruitment, or underage characters.
- Pimp career is completed first; the next career begins only after owner approval.

## 3. Document map (R3)

| # | Document | Scope | Status |
|---|----------|-------|--------|
| 1 | `LOCATION_001_MASTER_ARCHITECTURE.md` | This document — master index and constraints | Revised R3 |
| 2 | `PIMP_001_LOCATION_DIRECTORY.md` | Pimp location directory (IDs, districts, types, purposes, access) | (unchanged from R2) |
| 3 | `PIMP_001_NPC_DIRECTORY.md` | NPC directory — 3 layers, correct districts vs Hydro | (unchanged from R2) |
| 4 | `PIMP_001_NPC_SCHEDULES_AND_RELATIONSHIPS.md` | NPC schedules, per-player trust/relationship, recruitment outcomes | (unchanged from R2) |
| 5 | `PIMP_001_INTERIOR_REQUIREMENTS.md` | Interior scenes: entry/exit, access, rooms, NPC placement, security | (unchanged from R2) |
| 6 | `PIMP_001_OBJECTIVE_CATALOG.md` | Pimp objectives: recruitment, crew management, clients, business | (unchanged from R2) |
| 7 | `SHARED_OBJECTIVE_FRAMEWORK.md` | Reusable objective families shared across all 8 careers | (unchanged from R2) |
| 8 | `SHARED_LOCATION_AND_NPC_REGISTRY.md` | Master registry — validated against Hydro, multi-career, no data duplication | Revised R3 |
| 9 | `LOCATION_001_MULTIPLAYER_AND_PERFORMANCE.md` | 100 players/shard design — shared NPC supports many players | Revised R3 |
| 10 | `LOCATION_001_OWNER_DECISIONS_REQUIRED.md` | Decisions pending owner approval + R3 change summary | Revised R3 |
| 11 | `PIMP_001_NPC_ROSTER_PROPOSAL.md` | Proposed NPC roster — 3 layers, visual_build_variant, full colors | Revised R3 |
| 12 | `PIMP_001_NPC_RELATIONSHIP_DATA_MODEL.md` | Per-player relationship data model — world vs relationship vs crew state | Revised R3 |
| 13 | `PIMP_001_RECRUITMENT_OWNERSHIP_RULES.md` | Recruitment ownership rules — authoritative ownership record | Revised R3 |

## 4. Established technical context

Source: `README.md`, the audited repository state at `e348dcb`, and Hydro files.

- **Engine:** Godot 4.7.2 stable, `gl_compatibility` renderer.
- **Server model:** Authoritative server. Two official shards (`shard_01`, `shard_02`), 100 players/shard target, each hosting Oakland and Chicago.
- **Persistence:** Centralized Authentication and Persistence Gateway; single-writer SQLite in WAL `FULL` mode.
- **City IDs:** `oakland` and `chicago` (validated by `CityConfig.validate()` and `WorldTopology`).
- **Shard IDs:** `shard_01` and `shard_02` (validated by `WorldTopology.is_valid_shard_id`).
- **Reserved directories:** `scripts/systems/` (careers, missions, NPCs, economy) and `data/` (declarative data) are reserved for this work.
- **Existing dependency:** `data/npcs/npc_builder.gd` references `NpcRoster.NPCS`. `data/npcs/npc_roster.gd` does not exist (broken dependency). This assignment documents the proposed roster; it does not implement it.
- **Reference architecture:** `data/vehicles/vehicle_roster.gd` (`class_name VehicleRoster`, extends `RefCounted`, `const VEHICLES: Dictionary`) is the established roster/builder convention the NPC roster should mirror.
- **Hydro geography (established, read-only):** `tools/oakland_geo_qa/registry.example.json` defines exactly three district IDs: `downtown`, `west_oakland`, `lake_merritt`. Only `downtown` has a name mapping (`"Downtown Oakland"`). `scripts/shared/oakland_block_spec.gd` defines a single 120m x 120m Oakland city block. No location registry beyond this example exists in the audited state.

## 5. NPC architecture: three distinct layers (R3)

The NPC system is split into three layers so no single record owns more than its domain, and authoritative data is never duplicated across records.

### Layer 1 — Shared NPC Identity and Appearance

Immutable, static data shared across all players. Consumed by `npc_builder.gd` for visual spawning. One row per NPC ID.

| Field | Type | Owner | Description |
|---|---|---|---|
| `id` | String | roster | Stable snake_case NPC key (primary key) |
| `display_name` | String | roster / npc_builder | Human-readable name |
| `category` | String | roster | NPC category (business_contact, potential_recruit, rival, informant, recurring_client, ...) |
| `role` | String | roster | Career or civilian role |
| `visual_build_variant` | String | roster | Declared variant (`standard` or `dress`). NOTE: current `npc_builder.gd` does NOT read this field; it branches on `npc_key == "boss_female_01"`. See `PIMP_001_NPC_ROSTER_PROPOSAL.md` Section 6. |
| `height_m` | float | roster / npc_builder | Character height in meters |
| `colors` | Dictionary | roster / npc_builder | Color palette (skin, hair, jewelry_metal always; variant-specific keys per Section 6) |

### Layer 2 — Shared NPC Definition

NPC-owned, static data shared across all players. Describes what the NPC is capable of and how they behave. One row per NPC ID.

| Field | Type | Description |
|---|---|---|
| `skills` | Dictionary | NPC-owned current ability, each with current value + potential ceiling (see `PIMP_001_NPC_ROSTER_PROPOSAL.md` Section 5) |
| `attributes` | Dictionary | NPC traits: charisma, reliability, discretion, nerve (0..100) |
| `personality` | String | Archetype |
| `behavior` | String | Behavioral description |
| `dialogue_personality` | String | Conversation tone |
| `conversation_opportunities` | Array[String] | Conversation topic IDs |
| `schedule` | Dictionary | Default week-day → time-block → location ID or null |
| `availability` | String | `always`, `scheduled`, `appointment`, `rare` |
| `recruitment_eligibility` | Dictionary | Whether recruitment can be attempted |
| `recruitment_requirements` | Dictionary | Skill/rep/relationship/circumstance thresholds |
| `side_objectives` | Array[String] | Side objective IDs involving this NPC |
| `relationship_progression` | Dictionary | Relationship tiers and unlocks |
| `decline_reasons` | Array[String] | Why the NPC might decline recruitment |
| `leave_conditions` | Array[String] | Conditions under which the NPC leaves a crew |
| `reputation` | int | NPC-owned community reputation 0..100 (shared, not per-player) |

### Layer 3 — Persistent Runtime State

Live state owned by the server, stored in Gateway persistence. Never read by `npc_builder.gd`. Split into three sub-records so authoritative data is not duplicated.

#### Layer 3a — Shared NPC World State

One row per NPC per shard. The single source of truth for where the NPC is and what they are doing in the world.

| Field | Type | Description |
|---|---|---|
| `npc_id` | String | Stable NPC key (primary key) |
| `current_location` | String or null | NPC's current world location ID |
| `schedule_state` | String | Current schedule block |
| `availability` | String | Current availability derived from schedule |
| `world_events` | Array[String] | World-level events affecting the NPC |
| `is_recruited` | bool | Whether the NPC is currently recruited into a crew |

#### Layer 3b — Player-NPC Relationship State

One row per player-NPC pair. Independent per player; never overwrites another player's record.

| Field | Type | Description |
|---|---|---|
| `player_id` | String | Player identifier |
| `npc_id` | String | Stable NPC key |
| `trust` | int | Player-specific trust 0..100 |
| `relationship` | int | Player-specific relationship -100..100 |
| `interaction_history` | Array[String] | Summary of past interactions |
| `player_memories` | Array[String] | Player-specific memories |
| `relationship_progression` | Dictionary | Player-specific progression tier and unlocks |

**Primary key:** (`player_id`, `npc_id`).

#### Layer 3c — Crew Ownership State

The **authoritative** source of truth for recruitment ownership. One row per recruited NPC.

| Field | Type | Description |
|---|---|---|
| `npc_id` | String | Stable NPC key (primary key) |
| `owning_player_id` | String | Player ID of the crew that recruited this NPC |
| `recruitment_timestamp` | int | Unix timestamp of recruitment |
| `crew_role` | String | NPC's role in the crew (earner, associate, ...) |
| `loyalty` | int | Crew-specific loyalty to the owning player 0..100 |
| `morale` | int | Crew-specific morale 0..100 |
| `ownership_status` | String | `recruited`, `departed`, `available` |

**Primary key:** `npc_id`. At most one row per NPC.

**Layer separation rule:**
- Layer 1 is read only by `npc_builder.gd` (visual fields).
- Layer 2 is read by career systems (static definition).
- Layer 3 is read/written by the server at runtime (live state).
- `npc_builder.gd` never reads Layer 2 or Layer 3.
- Loyalty and morale live ONLY in Layer 3c (crew ownership), never in Layer 3b (player relationship).
- `current_location` and `schedule_state` live ONLY in Layer 3a (shared world state), never in Layer 3b (per-player relationship).

## 6. Architecture principles (R3)

1. **One objective framework, many careers.** `SHARED_OBJECTIVE_FRAMEWORK.md` defines reusable families. Each career supplies its own skills, reputation, dialogue, rewards, and failures. No eight separate copies.
2. **One relationship model, many careers.** `PIMP_001_NPC_RELATIONSHIP_DATA_MODEL.md` defines per-player relationship records shared across careers.
3. **One shared NPC identity, many player relationships.** One NPC exists per shard; each player has their own trust/relationship record with that NPC.
4. **One authoritative recruitment ownership record.** The crew ownership record (Layer 3c) controls whether an NPC can be recruited; the relationship record (Layer 3b) does not independently control ownership.
5. **Locations are career-agnostic venues.** A venue supports different interactions depending on the player's career, skills, reputation, and relationships.
6. **Persistent vs. ambient NPCs.** Important NPCs are persistent and server-authoritative; ambient NPCs are lightweight, non-persistent, simulated only near players.
7. **Schedule-driven activation.** NPCs appear at locations according to time-of-day/weekday schedules (shared world state).
8. **Server-authoritative interactions.** Recruitment, relationship changes, and objective state are resolved on the server.
9. **No duplicate world NPCs.** Recruitment ownership and duplicate prevention ensure one server-owned instance per NPC; players cannot each spawn their own copy.

## 7. Data flow (documentation only)

```
Player approach -> Server validates eligibility (career, skill, reputation,
relationship, schedule, location) -> Objective offered -> Player negotiates ->
Server checks Layer 3c ownership record -> Server records outcome
(accept/decline/time/leave) in Layer 3b/3c -> Replication to relevant clients.
```

## 8. Hydro geography validation (R2/R3)

Per `tools/oakland_geo_qa/registry.example.json`, exactly three district IDs exist:
- `downtown` — named "Downtown Oakland"
- `west_oakland` — ID only, no name mapping
- `lake_merritt` — ID only, no name mapping

All Pimp location district assignments are validated against this registry. Districts not present (`uptown`, `jack_london`, `temescal`, `broadway`, `piedmont`, `old_oakland`) require Hydro approval before use. No geography or road layout is changed in this assignment.

## 9. Status

Revision 3 corrects R2: one authoritative recruitment ownership record, shared world state separated from per-player relationship state, loyalty/morale moved exclusively to crew ownership, consolidated skills/potential structure, accurate visual-build documentation against the real `npc_builder.gd`, and Rosalie reclassified as non-recruitable business contact/venue operator. All NPC values remain **proposed pending owner approval**.
