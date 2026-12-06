# PIMP-001 NPC RELATIONSHIP DATA MODEL

**Status:** Proposed design documentation (pending owner approval)
**Career scope:** All 8 careers (Pimp is career 1)
**Branch/commit:** `kilo/location-001` @ `e348dcb` (baseline) / `6cc09de` (R3)
**Revision:** R3 — world state vs relationship state vs crew ownership state

## 1. Purpose

Defines the data model for NPC relationships. One shared NPC identity exists per shard; each player has an independent relationship record with that NPC. A player's relationship with an NPC never overwrites another player's relationship. This model is shared across all eight careers; Pimp is the first career to use it.

Revision 3 corrects the model into three sub-records so authoritative data is not duplicated:
- **Shared NPC world state** (Layer 3a): current location, schedule state, availability, world events, recruitment flag — one row per NPC per shard.
- **Player-NPC relationship state** (Layer 3b): trust, relationship, interaction history, player memories — one row per player-NPC pair.
- **Crew ownership state** (Layer 3c): owning player, recruitment timestamp, crew role, loyalty, morale — the authoritative source of truth for recruitment ownership. One row per recruited NPC.

## 2. Established context

- Server-authoritative relationship state stored in Gateway persistence.
- One NPC instance per shard (`SHARED_LOCATION_AND_NPC_REGISTRY.md`).
- No production gameplay code; documentation only.

## 3. Data model: three tables (proposed)

Relationship data is modeled as three conceptual tables. Implementation structure (single table vs separate tables) is unapproved.

### Table 1 — NPC Identity (shared, one row per NPC)

Static definition data, shared across all players. Lives in `NpcRoster.NPCS` Layer 1+2.

| Field | Type | Description |
|---|---|---|
| `npc_id` | String | Stable NPC key (primary key) |
| `display_name` | String | Human-readable name |
| `category` | String | NPC category |
| `role` | String | Career or civilian role |
| `reputation` | int | NPC-owned community reputation 0..100 (shared, not per-player) |

### Table 2 — Shared NPC World State (one row per NPC per shard)

Live world state shared across all players. The single source of truth for where the NPC is and whether they are recruited.

| Field | Type | Description |
|---|---|---|
| `npc_id` | String | Stable NPC key (primary key) |
| `current_location` | String or null | NPC's current world location ID |
| `schedule_state` | String | Current schedule block |
| `availability` | String | Current availability derived from schedule |
| `world_events` | Array[String] | World-level events affecting the NPC |
| `is_recruited` | bool | Whether the NPC is currently recruited into a crew |

**Primary key:** `npc_id`.

### Table 3 — Player-NPC Relationship State (one row per player-NPC pair)

Live, per-player relationship state. **Not** in `NpcRoster.NPCS`. Independent per player.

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

### Table 4 — Crew Ownership State (one row per recruited NPC)

The **authoritative** source of truth for recruitment ownership. The relationship record (Table 3) does NOT independently control ownership.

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

## 4. Placement rules (R3 correction)

1. `current_location` and `schedule_state` live ONLY in Table 2 (shared world state). They do NOT appear in Table 3 (per-player relationship). An NPC has one shared world schedule and location on the shard.
2. Loyalty and morale live ONLY in Table 4 (crew ownership), associated with the owning player. They do NOT appear in Table 3. One player's crew management never affects another player's relationship record.
3. `is_recruited` lives ONLY in Table 2 and is derived from Table 4 (`ownership_status == "recruited"`). It is not stored independently in Table 3.
4. `reputation` (Table 1) is NPC-owned and shared across all players; it is not per-player.

## 5. Per-player relationship rules (proposed)

1. **Independence:** Player A's `trust`/`relationship` with NPC X does not affect Player B's `trust`/`relationship` with NPC X.
2. **Server-authoritative:** All relationship changes are resolved on the server; clients never write relationship state.
3. **Write on change only:** Relationship deltas are persisted on interaction outcomes, not per-frame.
4. **Replication scope:** A player's relationship record is replicated only to that player (and party, if applicable). Other players cannot see another player's relationship with an NPC.
5. **Shared NPC-owned reputation:** `reputation` (Table 1) is NPC-owned and shared across all players; it is not per-player.

## 6. Example: two players, one NPC

Lola Monroe (`performer_lola_01`) exists once on shard_01.

**Table 2 (world state):**
| npc_id | current_location | schedule_state | is_recruited |
|---|---|---|---|
| `performer_lola_01` | `loc_venue_grand_orpheum` | `evening` | false |

**Table 3 (relationship state):**
| player_id | npc_id | trust | relationship |
|---|---|---|---|
| `player_a` | `performer_lola_01` | 40 | +30 |
| `player_b` | `performer_lola_01` | 15 | +5 |

**Table 4 (crew ownership):** empty (Lola not yet recruited).

Player A can attempt recruitment (trust 40 ≥ threshold). Player B cannot yet (trust 15 < threshold). If Player A recruits Lola, Table 4 gains a row with `owning_player_id = player_a`, Table 2 `is_recruited` becomes true, and Player B sees Lola as unavailable for recruitment. Player B's relationship with Lola remains +5 and is unaffected.

## 7. Relationship progression tiers (proposed)

Tiers are keyed by relationship range and apply per player-NPC pair (Table 3).

| Relationship range | Tier | Unlocks |
|---|---|---|
| -100 to -61 | Hostile | Refuses most interactions |
| -60 to -31 | Unfriendly | Refuses sensitive interactions |
| -30 to 0 | Neutral | Casual conversation only |
| 1 to 24 | Acquaintance | Share information |
| 25 to 49 | Trusted | Negotiation, recruitment attempt |
| 50 to 74 | Close | Private meeting, crew management |
| 75 to 100 | Ally | Priority access, side objectives |

## 8. Persistent events and memories (proposed)

`player_memories` (Table 3) records player-specific significant events:
- `first_met` — Player first spoke with the NPC
- `favor_granted` — Player did a significant favor
- `slight` — Player slighted or ignored the NPC
- `recruitment_declined` — NPC declined player's recruitment offer
- `recruitment_accepted` — NPC joined player's crew
- `departed` — NPC left player's crew

`world_events` (Table 2) records world-level events (shared across players):
- `npc_relocated` — NPC moved to a new scheduled location
- `venue_closed` — NPC's primary location closed

Events are appended (not overwritten).

## 9. Multiplayer and persistence (summary)

- Table 2 (world state) is stored in Gateway persistence, one row per NPC per shard.
- Table 3 (relationship state) is one row per player-NPC pair; no automatic overwrite between players.
- Table 4 (crew ownership) is one row per recruited NPC; at most one owning player.
- Database writes occur on state-changing events only.

## 10. Assumptions requiring owner approval

- Table structure (single vs separate tables) is unapproved.
- Whether `is_recruited` is derived from Table 4 or stored independently in Table 2 is unapproved.
- Relationship tier thresholds are unapproved.
- Persistent event types and retention policy are unapproved.
