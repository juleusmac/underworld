# LOCATION-001 MULTIPLAYER AND PERFORMANCE

**Status:** Proposed design documentation (pending owner approval)
**Career scope:** Pimp (career 1 of 8)
**Target:** 100 players per server (shard)
**Branch/commit:** `kilo/location-001` @ `e348dcb` (baseline) / `6cc09de` (R3)
**Revision:** R3 — shared NPC supports many players without duplication

## 1. Purpose

Defines the multiplayer and performance design for Pimp NPCs and locations in LOCATION-001, targeting 100 players per shard. Revision 3 explains how one shared NPC identity can support 100 players without creating duplicate world NPCs, without duplicating recruitment ownership, without duplicating world schedules, without allowing conflicting simultaneous interactions, without writing unnecessary database updates, and without exposing private player-NPC relationship data to other players.

**This is a design, not a load test.** 100-player performance has not been proven; load testing is required before launch.

## 2. Established context

- Godot 4.7.2, authoritative server, two shards (`shard_01`, `shard_02`), 100 players/shard target (README).
- Centralized Authentication and Persistence Gateway; single-writer SQLite in WAL `FULL` mode.
- Server-authoritative city simulation processes (`scripts/server/city/`).
- Gateway city registry (`scripts/server/gateway/gateway_city_registry.gd`) tracks Oakland and Chicago nodes per shard.
- No production gameplay code; documentation only.

## 3. One shared NPC identity, many player relationships

- One persistent NPC instance exists per shard (shared identity: Layer 1 appearance + Layer 2 definition).
- Each player has an independent relationship record with that NPC (Layer 3b: trust, relationship, interaction history, player memories, relationship progression).
- Player A's relationship with Lola Monroe does not affect Player B's relationship with Lola Monroe.
- Relationship state is stored server-side in Gateway persistence and replicated only to the relevant player.

## 4. One shared world state, not duplicated

- The shared NPC world state (Layer 3a) holds ONE `current_location`, ONE `schedule_state`, ONE `availability`, and ONE `is_recruited` flag per NPC per shard.
- World schedules are NOT duplicated per player. All players see the same NPC at the same scheduled location.
- Recruitment ownership is NOT duplicated. The crew ownership record (Layer 3c) holds at most one `owning_player_id` per NPC.
- `is_recruited` in world state is derived from the ownership record; it is not stored independently.

## 5. Server-authoritative NPC interactions

All NPC interactions are resolved on the server:
- Approach eligibility (career, skill, reputation, relationship, schedule, location).
- Recruitment outcome (accept / decline / ask_for_time / unavailable).
- Relationship, trust, loyalty, morale changes (per player-NPC pair or crew ownership).
- Objective offer, step progress, and completion.
- Access control to reputation/private locations.

Clients send intent; the server validates and applies; results are replicated to clients. Clients never authorize NPC state changes.

## 6. Prevention of conflicting simultaneous interactions

- Recruitment attempts are serialized server-side (first valid request wins; atomic ownership write).
- Once `ownership_status = "recruited"` with an `owning_player_id`, other players' recruitment attempts return `unavailable`.
- World state (`current_location`, `schedule_state`) is updated by the server only; clients never write it.
- Private relationship data is never exposed to other players; each player sees only their own trust/relationship with an NPC.

## 7. Persistent vs ambient NPCs

| Class | Simulated | Saved | Replicated | Examples |
|---|---|---|---|---|
| `persistent` | Always, server-side | Yes | Yes, when players are in the same location | Named NPCs (madam, bartender, performer, contacts, clients, rivals) |
| `ambient` | Near players only, server-spawned | No | Limited (visual only) | Background crowd, generic bar patrons, street pedestrians |

Persistent NPCs have identity, schedules, relationships, and server-owned state. Ambient NPCs provide atmosphere and have no relationships or individual persistence.

## 8. NPC simulation distance

- NPCs are simulated (schedule ticked, AI evaluated) only when at least one player is within the simulation distance of the NPC's current location, or when the NPC is at a location with active player-related objectives.
- NPCs outside simulation distance are frozen at their last scheduled state; they resume when a player enters range or their scheduled block activates.
- Exact simulation distance (meters / cells) is unapproved and must be tuned and load-tested.

## 9. Schedules and location-based activation

- Each persistent NPC follows a time-of-day/weekday schedule (Layer 2 definition, Layer 3a world state).
- The server advances schedule blocks and activates/deactivates NPCs at their scheduled locations.
- An NPC is only present at a location during its scheduled block; off-schedule, the NPC is unavailable and not simulated at that location.
- Schedule updates run on the server tick; clients see the NPC at the scheduled location via replication.

## 10. Shared vs player-specific opportunities

| Type | Description | Replication |
|---|---|---|
| `shared` | Opportunity available to all qualifying players at a location | Replicated to all players in the location |
| `player_specific` | Opportunity tied to one player's relationship/objective with an NPC | Replicated only to that player (and party, if applicable) |

The same location can offer both shared and player-specific opportunities simultaneously, filtered by career, skills, reputation, and relationships.

## 11. Interior instancing and capacity

- Public interiors are shared instances up to a capacity cap (`PIMP_001_INTERIOR_REQUIREMENTS.md`).
- Private/interior meetings are instanced per party or player group.
- Capacity is enforced by the server; excess players are queued or refused entry.
- Interiors load on entry and unload on exit; only active interiors consume simulation budget.

## 12. NPC state persistence

Persistent NPC state is stored server-side in Gateway persistence:
- Per-player relationship, trust (player-NPC pair, Layer 3b).
- NPC-owned reputation (NPC-wide, shared, Layer 2).
- Crew status, loyalty, morale for recruited NPCs (crew ownership, Layer 3c).
- Schedule position and current location (world state, Layer 3a).
- Recruitment ownership (`owning_player_id`, Layer 3c).

State is written on state-changing events (interaction outcome, recruitment, relationship change, objective completion), not per-frame.

## 13. Database write frequency (proposed)

- **Write on change only:** relationship/trust/loyalty/morale updates, recruitment, objective completion, access grants.
- **No per-frame writes.** Schedule ticks and ambient simulation are in-memory and not persisted every tick.
- **Batching:** relationship deltas may be accumulated and flushed on interaction end or at defined save points, subject to durability requirements.
- **SQLite WAL FULL single-writer:** writes are serialized through the Gateway writer; concurrent player interactions are queued by the server.

Write frequency targets must be validated by load testing; no numbers are claimed here.

## 14. NPC visibility and replication

- Persistent NPCs are replicated to clients in the same location/interior: position, schedule block, and high-level state (available / busy / unavailable).
- Full relationship state is NOT replicated to other players; it is private to the owning player-NPC pair.
- Ambient NPCs are represented visually (crowd) without per-NPC replication.
- NPCs relevant to a player's active objectives are prioritized for replication.

## 15. Preventing per-player duplicate world NPCs

- The server owns exactly one instance of each persistent NPC per shard (`SHARED_LOCATION_AND_NPC_REGISTRY.md`).
- Recruitment is a server-mediated transfer of ownership; a recruited NPC leaves the world pool and joins the recruiting player's crew (`is_recruited = true`).
- Other players see that NPC as belonging to a crew (or unavailable), not as a recruitable world NPC.
- Players cannot spawn their own copy of a world NPC; client spawn requests for world NPC IDs are rejected.

## 16. Performance targets (unproven)

- Target: 100 players per shard across Oakland and Chicago.
- Design aims to keep per-player NPC simulation cost low via simulation distance, schedule-based activation, ambient/non-persistent crowd, and event-driven persistence.
- **No load test has been performed.** Do not claim 100-player performance is proven.

## 17. Assumptions requiring owner approval

- Simulation distance, schedule tick rate, capacity caps, interior instancing model, database write batching, replication frequency, and ambient crowd representation are all unapproved and require tuning plus load testing.
