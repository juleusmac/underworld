# PIMP-001 NPC RELATIONSHIP DATA MODEL

**Status:** Proposed design documentation (pending owner approval)
**Career scope:** All 8 careers (Pimp is career 1)
**Branch/commit:** `kilo/location-001` @ `e348dcb`
**Revision:** R2 — new document, per-player relationship records

## 1. Purpose

Defines the data model for NPC relationships. One shared NPC identity exists per shard; each player has an independent relationship record with that NPC. A player's relationship with an NPC never overwrites another player's relationship. This model is shared across all eight careers; Pimp is the first career to use it.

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

### Table 2 — Player-NPC Relationship (one row per player-NPC pair)

Live, per-player relationship state. Layer 3 persistent state. **Not** in `NpcRoster.NPCS`.

| Field | Type | Description |
|---|---|---|
| `player_id` | String | Player identifier |
| `npc_id` | String | Stable NPC key |
| `trust` | int | Player-specific trust 0..100 |
| `relationship` | int | Player-specific relationship -100..100 |
| `loyalty` | int | Loyalty to this player's crew 0..100 |
| `morale` | int | Current morale 0..100 (crew NPCs) |
| `recruited_by` | String or null | Player ID who recruited this NPC |
| `recruited_at` | int or null | Unix timestamp of recruitment |
| `current_location` | String or null | NPC's current location ID |
| `schedule_state` | String | Current schedule block |
| `persistent_events` | Array[String] | Event/memory IDs affecting this relationship |
| `last_interaction_at` | int | Unix timestamp of last interaction |
| `updated_at` | int | Unix timestamp of last state change |

**Primary key:** (`player_id`, `npc_id`).

### Table 3 — Recruitment Ownership (one row per recruited NPC)

Tracks which player crew a recruited NPC belongs to. Derivable from Table 2 `recruited_by`, but kept as a dedicated ownership index for fast duplicate-prevention checks.

| Field | Type | Description |
|---|---|---|
| `npc_id` | String | Stable NPC key (primary key) |
| `recruited_by` | String | Player ID of the recruiting crew |
| `recruited_at` | int | Unix timestamp of recruitment |
| `crew_role` | String | NPC's role in the crew (earner, associate, etc.) |

**Primary key:** `npc_id`. At most one row per NPC.

## 4. Per-player relationship rules (proposed)

1. **Independence:** Player A's `trust`/`relationship` with NPC X does not affect Player B's `trust`/`relationship` with NPC X.
2. **Server-authoritative:** All relationship changes are resolved on the server; clients never write relationship state.
3. **Write on change only:** Relationship deltas are persisted on interaction outcomes, not per-frame.
4. **Replication scope:** A player's relationship record is replicated only to that player (and party, if applicable). Other players cannot see another player's relationship with an NPC.
5. **Shared NPC-owned reputation:** `reputation` (Table 1) is NPC-owned and shared across all players; it is not per-player.

## 5. Example: two players, one NPC

Lola Monroe (`performer_lola_01`) exists once on shard_01.

| player_id | npc_id | trust | relationship | recruited_by |
|---|---|---|---|---|
| `player_a` | `performer_lola_01` | 40 | +30 | null |
| `player_b` | `performer_lola_01` | 15 | +5 | null |

Player A can attempt recruitment (trust 40 ≥ threshold). Player B cannot yet (trust 15 < threshold). If Player A recruits Lola, `recruited_by` = `player_a`; Player B sees Lola as unavailable for recruitment. Player B's relationship with Lola remains +5 and is unaffected by Player A's recruitment.

## 6. Relationship progression tiers (proposed)

Tiers are keyed by relationship range and apply per player-NPC pair.

| Relationship range | Tier | Unlocks |
|---|---|---|
| -100 to -61 | Hostile | Refuses most interactions |
| -60 to -31 | Unfriendly | Refuses sensitive interactions |
| -30 to 0 | Neutral | Casual conversation only |
| 1 to 24 | Acquaintance | Share information |
| 25 to 49 | Trusted | Negotiation, recruitment attempt |
| 50 to 74 | Close | Private meeting, crew management |
| 75 to 100 | Ally | Priority access, side objectives |

## 7. Persistent events and memories (proposed)

`persistent_events` records significant events affecting a player-NPC relationship, e.g.:
- `recruited` — NPC joined the player's crew
- `departed` — NPC left the player's crew
- `betrayal` — A side objective ended in betrayal
- `favor_granted` — Player did a significant favor
- `slight` — Player slighted or ignored the NPC

Events are appended (not overwritten) and can be referenced by recruitment requirements, dialogue gating, and side objective eligibility.

## 8. Multiplayer and persistence (summary)

- Relationship records are stored in Gateway persistence (single-writer SQLite WAL FULL).
- One row per player-NPC pair; no automatic overwrite between players.
- Recruitment ownership is tracked in Table 3 and enforced server-side.
- Database writes occur on state-changing events only.

## 9. Assumptions requiring owner approval

- Table structure (single vs separate tables) is unapproved.
- Whether `recruited_by` lives in Table 2 only or also in Table 3 is unapproved.
- Relationship tier thresholds are unapproved.
- Persistent event types and retention policy are unapproved.
