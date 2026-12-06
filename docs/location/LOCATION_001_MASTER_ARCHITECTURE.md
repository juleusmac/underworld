# LOCATION-001 MASTER ARCHITECTURE

**Status:** Proposed design documentation (pending owner approval)
**Career scope:** Pimp (career 1 of 8)
**Branch/commit:** `kilo/location-001` @ `e348dcb`
**Revision:** R2 — NPC architecture and design corrections

## 1. Purpose

LOCATION-001 defines the location-driven career foundation for **1929 GAME ST. — THE UNDERWORLD**. The first career delivered is **Pimp**. All location, NPC, objective, schedule, relationship, interior, and multiplayer systems for LOCATION-001 are designed so they can be reused by the remaining seven careers without duplicating the underlying objective or relationship system.

This document is the master index and architectural summary for the LOCATION-001 design documents. Revision 2 corrects the NPC architecture into three distinct layers (identity/appearance, definition/gameplay, persistent state), fixes the visual-build dependency, corrects multiplayer relationships, defines recruitment ownership, separates skills from attributes and potential, completes all NPC appearances, and validates locations against Hydro geography.

## 2. Design constraints (established)

- **No production gameplay code** in this assignment. Documentation only.
- **No changes to** `data/npcs/npc_builder.gd` or any other runtime script.
- **No changes to** Ziva, Neon, or Hydro files. No graphics, Blender, GLB, terrain, materials, lighting, or shader changes. No geography or road layout changes. No Godot renderer or physics changes.
- **No changes to** Git history. No merges, resets, cleanup, deletion, or history rewriting.
- All Pimp interactions must remain **adult, voluntary, consensual, and non-explicit**.
- No trafficking, coercion, forced recruitment, or underage characters.
- Pimp career is completed first; the next career begins only after owner approval.

## 3. Document map (R2)

| # | Document | Scope | Status |
|---|----------|-------|--------|
| 1 | `LOCATION_001_MASTER_ARCHITECTURE.md` | This document — master index and constraints | Revised R2 |
| 2 | `PIMP_001_LOCATION_DIRECTORY.md` | Pimp location directory (IDs, districts, types, purposes, access) | (unchanged from R1) |
| 3 | `PIMP_001_NPC_DIRECTORY.md` | NPC directory — 3 layers, correct districts vs Hydro | Revised R2 |
| 4 | `PIMP_001_NPC_SCHEDULES_AND_RELATIONSHIPS.md` | NPC schedules, per-player trust/relationship, recruitment outcomes | Revised R2 |
| 5 | `PIMP_001_INTERIOR_REQUIREMENTS.md` | Interior scenes: entry/exit, access, rooms, NPC placement, security | (unchanged from R1) |
| 6 | `PIMP_001_OBJECTIVE_CATALOG.md` | Pimp objectives: recruitment, crew management, clients, business | (unchanged from R1) |
| 7 | `SHARED_OBJECTIVE_FRAMEWORK.md` | Reusable objective families shared across all 8 careers | (unchanged from R1) |
| 8 | `SHARED_LOCATION_AND_NPC_REGISTRY.md` | Master registry — validated against Hydro, multi-career | Revised R2 |
| 9 | `LOCATION_001_MULTIPLAYER_AND_PERFORMANCE.md` | 100 players/shard design — recruitment ownership, shared NPC | Revised R2 |
| 10 | `LOCATION_001_OWNER_DECISIONS_REQUIRED.md` | Decisions pending owner approval | Revised R2 |
| 11 | `PIMP_001_NPC_ROSTER_PROPOSAL.md` | Proposed NPC roster — 3 layers, visual_build_variant, full colors | Revised R2 |
| 12 | `PIMP_001_NPC_RELATIONSHIP_DATA_MODEL.md` | New — per-player relationship data model | Added R2 |
| 13 | `PIMP_001_RECRUITMENT_OWNERSHIP_RULES.md` | New — recruitment ownership rules and scenarios | Added R2 |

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

## 5. NPC architecture: three distinct layers (R2 correction)

The NPC system is split into three layers so the visual builder never owns live gameplay state.

### Layer 1 — NPC Identity and Appearance (static data)

Consumed by `npc_builder.gd` for visual spawning. Static, read-only, shared across all players.

| Field | Type | Owner | Description |
|---|---|---|---|
| `id` | String | roster | Stable snake_case NPC key |
| `display_name` | String | roster / npc_builder | Human-readable name |
| `height_m` | float | roster / npc_builder | Character height in meters |
| `visual_build_variant` | String | roster | `"standard"` or `"dress"` — explicit variant, not key-based |
| `colors` | Dictionary | roster / npc_builder | Color palette (skin, hair, jewelry_metal, + variant-specific) |

### Layer 2 — NPC Definition and Gameplay (static data)

Consumed by career systems (Pimp first, then others). Static, read-only, shared across all players. Career-agnostic where possible.

| Field | Type | Description |
|---|---|---|
| `category` | String | NPC category (potential_recruit, crew, independent_worker, recurring_client, club_owner_manager, bartender, business_contact, informant, rival, ambient) |
| `role` | String | Career or civilian role |
| `district` | String | Hydro-validated district key |
| `primary_location` | String | Location ID where usually found |
| `secondary_location` | String | Alternate location, or null |
| `personality` | String | Archetype |
| `behavior` | String | Behavioral description |
| `skills` | Dictionary | NPC current ability: `{ "game": int, "mouthpiece": int, "negotiation": int, "networking": int, "leadership": int, ... }` 0..100 |
| `attributes` | Dictionary | NPC traits: `{ "charisma": int, "reliability": int, "discretion": int, "nerve": int, ... }` 0..100 |
| `potential` | Dictionary | NPC long-term growth ceiling: `{ "game": int, "mouthpiece": int, ... }` 0..100 |
| `dialogue_personality` | String | Conversation tone |
| `conversation_opportunities` | Array[String] | Conversation topic IDs |
| `recruitment_eligibility` | Dictionary | Whether recruitment can be attempted |
| `recruitment_requirements` | Dictionary | Skill/rep/relationship/circumstance thresholds |
| `side_objectives` | Array[String] | Side objective IDs involving this NPC |
| `relationship_progression` | Dictionary | Relationship tiers and unlocks |
| `decline_reasons` | Array[String] | Why the NPC might decline recruitment |
| `leave_conditions` | Array[String] | Conditions under which the NPC leaves a crew |
| `schedule` | Dictionary | Weekday → time block → location ID or null |
| `availability` | String | `always`, `scheduled`, `appointment`, `rare` |
| `persistence` | String | `persistent` or `ambient` |
| `multiplayer_behavior` | String | `server_owned_shared` or `player_specific` |

### Layer 3 — Persistent NPC State (live, per player-NPC pair)

Owned by the server, stored in Gateway persistence. **Not** part of `NpcRoster.NPCS` and never touched by `npc_builder.gd`. One record per player-NPC pair.

| Field | Type | Description |
|---|---|---|
| `player_id` | String | Player who has this relationship |
| `npc_id` | String | The shared NPC identity |
| `trust` | int | Player-specific trust 0..100 |
| `relationship` | int | Player-specific relationship -100..100 |
| `loyalty` | int | Loyalty to this player's crew (only meaningful if recruited) |
| `morale` | int | Current morale 0..100 |
| `recruited_by` | String or null | Player ID who recruited this NPC, or null |
| `recruited_at` | int or null | Timestamp of recruitment |
| `current_location` | String or null | NPC's current location ID |
| `schedule_state` | String | Current schedule block |
| `persistent_events` | Array[String] | Event/memory IDs affecting this relationship |
| `last_interaction_at` | int | Timestamp of last player-NPC interaction |

**Layer separation rule:** `npc_builder.gd` reads only Layer 1 fields (`display_name`, `height_m`, `colors`, and indirectly `visual_build_variant` via the implementation change). It never reads Layer 2 or Layer 3. Gameplay systems read Layer 2 and Layer 3, never Layer 1 visual fields for logic decisions.

## 6. Architecture principles (R2)

1. **One objective framework, many careers.** `SHARED_OBJECTIVE_FRAMEWORK.md` defines reusable families. Each career supplies its own skills, reputation, dialogue, rewards, and failures. No eight separate copies.
2. **One relationship model, many careers.** `PIMP_001_NPC_RELATIONSHIP_DATA_MODEL.md` defines per-player relationship records shared across careers.
3. **One shared NPC identity, many player relationships.** One NPC exists per shard; each player has their own trust/relationship record with that NPC.
4. **Locations are career-agnostic venues.** A venue supports different interactions depending on the player's career, skills, reputation, and relationships.
5. **Persistent vs. ambient NPCs.** Important NPCs are persistent and server-authoritative; ambient NPCs are lightweight, non-persistent, simulated only near players.
6. **Schedule-driven activation.** NPCs appear at locations according to time-of-day/weekday schedules.
7. **Server-authoritative interactions.** Recruitment, relationship changes, and objective state are resolved on the server.
8. **No duplicate world NPCs.** Recruitment ownership and duplicate prevention ensure one server-owned instance per NPC; players cannot each spawn their own copy.

## 7. Data flow (documentation only)

```
Player approach -> Server validates eligibility (career, skill, reputation,
relationship, schedule, location) -> Objective offered -> Player negotiates ->
Server records outcome (accept/decline/time/leave) in per-player relationship
record -> Replication to relevant clients.
```

## 8. Hydro geography validation (R2 correction)

Per `tools/oakland_geo_qa/registry.example.json`, exactly three district IDs exist:
- `downtown` — named "Downtown Oakland"
- `west_oakland` — ID only, no name mapping
- `lake_merritt` — ID only, no name mapping

All Pimp location district assignments in `PIMP_001_LOCATION_DIRECTORY.md` and `PIMP_001_NPC_DIRECTORY.md` are validated against this registry. Districts not present (`uptown`, `jack_london`, `temescal`, `broadway`, `piedmont`, `old_oakland`) require Hydro approval before use. No geography or road layout is changed in this assignment.

## 9. Status

Revision 2 corrects R1: three-layer NPC architecture, explicit `visual_build_variant`, per-player relationship records, recruitment ownership rules, separated skills/attributes/potential/current-ability, completed NPC appearances, and Hydro-validated districts. All NPC values remain **proposed pending owner approval**.
