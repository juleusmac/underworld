# LOCATION-001 MULTIPLAYER AND PERFORMANCE

**Status:** Proposed design documentation (pending owner approval)
**Career scope:** Pimp (career 1 of 8)
**Target:** 100 players per server (shard)
**Branch/commit:** `kilo/location-001` @ `e348dcb`

## 1. Purpose

Defines the multiplayer and performance design for Pimp NPCs and locations in LOCATION-001, targeting 100 players per shard. Covers server-authoritative interactions, persistent vs ambient NPCs, simulation distance, schedule/location activation, shared vs player-specific opportunities, interior instancing and capacity, NPC state persistence, database write frequency, recruitment ownership/duplicate prevention, NPC visibility/replication, and prevention of per-player duplicate world NPCs.

**This is a design, not a load test.** 100-player performance has not been proven; load testing is required before launch.

## 2. Established context

- Godot 4.7.2, authoritative server, two shards (`shard_01`, `shard_02`), 100 players/shard target (README).
- Centralized Authentication and Persistence Gateway; single-writer SQLite in WAL `FULL` mode.
- Server-authoritative city simulation processes (`scripts/server/city/`).
- No production gameplay code; documentation only.

## 3. Server-authoritative NPC interactions

All NPC interactions are resolved on the server:
- Approach eligibility (career, skill, reputation, relationship, schedule, location).
- Recruitment outcome (accept / decline / ask_for_time / unavailable).
- Relationship, trust, loyalty, morale changes.
- Objective offer, step progress, and completion.
- Access control to reputation/private locations.

Clients send intent; the server validates and applies; results are replicated to clients. Clients never authorize NPC state changes.

## 4. Persistent vs ambient NPCs

| Class | Simulated | Saved | Replicated | Examples |
|---|---|---|---|---|
| `persistent` | Always, server-side | Yes | Yes, when players are in the same location | Named NPCs (madam, bartender, performer, contacts, clients, rivals) |
| `ambient` | Near players only, server-spawned | No | Limited (visual only, not per-NPC state) | Background crowd, generic bar patrons, street pedestrians |

Persistent NPCs have identity, schedules, relationships, and server-owned state. Ambient NPCs provide atmosphere and have no relationships or individual persistence.

## 5. NPC simulation distance

- NPCs are simulated (schedule ticked, AI evaluated) only when at least one player is within the simulation distance of the NPC's current location, or when the NPC is at a location with active player-related objectives.
- NPCs outside simulation distance are frozen at their last scheduled state; they resume when a player enters range or their scheduled block activates.
- Exact simulation distance (meters / cells) is unapproved and must be tuned and load-tested.

## 6. Schedules and location-based activation

- Each persistent NPC follows a time-of-day/weekday schedule (`PIMP_001_NPC_SCHEDULES_AND_RELATIONSHIPS.md`).
- The server advances schedule blocks and activates/deactivates NPCs at their scheduled locations.
- An NPC is only present at a location during its scheduled block; off-schedule, the NPC is unavailable and not simulated at that location.
- Schedule updates run on the server tick; clients see the NPC at the scheduled location via replication.

## 7. Shared vs player-specific opportunities

| Type | Description | Replication |
|---|---|---|
| `shared` | Opportunity available to all qualifying players at a location (e.g. public venue performance, public recruitment at a club) | Replicated to all players in the location |
| `player_specific` | Opportunity tied to one player's relationship/objective with an NPC (e.g. private meet, personal side objective) | Replicated only to that player (and party, if applicable) |

The same location can offer both shared and player-specific opportunities simultaneously, filtered by career, skills, reputation, and relationships.

## 8. Interior instancing and capacity

- Public interiors are shared instances up to a capacity cap (see `PIMP_001_INTERIOR_REQUIREMENTS.md`).
- Private/interior meetings are instanced per party or player group.
- Capacity is enforced by the server; excess players are queued or refused entry.
- Interiors load on entry and unload on exit; only active interiors consume simulation budget.

## 9. NPC state persistence

Persistent NPC state is stored server-side in Gateway persistence:
- Per-player relationship, trust (player-NPC pair).
- NPC-owned reputation (NPC-wide).
- Crew status, loyalty, morale for recruited NPCs.
- Schedule position and current location.
- Recruitment ownership (which player recruited which NPC).

State is written on state-changing events (interaction outcome, recruitment, relationship change, objective completion), not per-frame.

## 10. Database write frequency (proposed)

- **Write on change only:** relationship/trust/loyalty/morale updates, recruitment, objective completion, access grants.
- **No per-frame writes.** Schedule ticks and ambient simulation are in-memory and not persisted every tick.
- **Batching:** relationship deltas may be accumulated and flushed on interaction end or at defined save points, subject to durability requirements.
- **SQLite WAL FULL single-writer:** writes are serialized through the Gateway writer; concurrent player interactions are queued by the server.

Write frequency targets must be validated by load testing; no numbers are claimed here.

## 11. Recruitment ownership and duplicate prevention

- Each world NPC is recruited by at most one player crew. The server records `recruited_by: player_id` on the NPC.
- Once recruited, the NPC is unavailable for recruitment by other players.
- If an NPC is already in a crew, other players' recruitment attempts return `unavailable` (or `decline` if the NPC is loyal to its current crew).
- Duplicate prevention is enforced server-side; clients cannot bypass by each spawning the NPC.

## 12. NPC visibility and replication

- Persistent NPCs are replicated to clients in the same location/interior: position, schedule block, and high-level state (available / busy / unavailable).
- Full relationship state is NOT replicated to other players; it is private to the owning player-NPC pair.
- Ambient NPCs are represented visually (crowd) without per-NPC replication.
- NPCs relevant to a player's active objectives are prioritized for replication.

## 13. Preventing per-player duplicate world NPCs

- The server owns exactly one instance of each persistent NPC per shard (`SHARED_LOCATION_AND_NPC_REGISTRY.md`).
- Recruitment is a server-mediated transfer of ownership; a recruited NPC leaves the world pool and joins the recruiting player's crew.
- Other players see that NPC as belonging to a crew (or unavailable), not as a recruitable world NPC.
- Players cannot spawn their own copy of a world NPC; client spawn requests for world NPC IDs are rejected.

## 14. Performance targets (unproven)

- Target: 100 players per shard across Oakland and Chicago.
- Design aims to keep per-player NPC simulation cost low via simulation distance, schedule-based activation, ambient/non-persistent crowd, and event-driven persistence.
- **No load test has been performed.** Do not claim 100-player performance is proven.

## 15. Assumptions requiring owner approval

- Simulation distance, schedule tick rate, capacity caps, interior instancing model, database write batching, replication frequency, and ambient crowd representation are all unapproved and require tuning plus load testing.
