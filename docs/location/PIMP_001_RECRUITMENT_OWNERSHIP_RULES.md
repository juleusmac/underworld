# PIMP-001 RECRUITMENT OWNERSHIP RULES

**Status:** Proposed design documentation (pending owner approval)
**Career scope:** Pimp (career 1 of 8)
**Branch/commit:** `kilo/location-001` @ `e348dcb` (baseline) / `6cc09de` (R3)
**Revision:** R3 — authoritative ownership record, serialization, release, durability

## 1. Purpose

Defines recruitment ownership rules for Pimp NPCs. Recruitment is a server-mediated, voluntary process. One world NPC can be recruited by at most one player crew. The crew ownership record (Layer 3c / Table 4) is the single authoritative source of truth for recruitment ownership. The player-NPC relationship record (Layer 3b / Table 3) does NOT independently control ownership.

This document covers the scenarios where multiple players interact with the same recruitable NPC, including simultaneous attempts, crew loss, departure, re-availability, and durability across disconnects, server restarts, and player inactivity.

## 2. Established context

- Recruitment depends on player Game, Mouthpiece, reputation, relationship, and circumstances — never automatic.
- NPCs may `accept`, `decline`, or `ask_for_time`.
- One shared NPC instance per shard; per-player relationship records (`PIMP_001_NPC_RELATIONSHIP_DATA_MODEL.md`).
- No production gameplay code; documentation only.
- All interactions adult, voluntary, consensual, non-explicit. No trafficking, coercion, forced recruitment, or underage characters.

## 3. Ownership model (proposed)

- The crew ownership record (Layer 3c) holds `npc_id`, `owning_player_id`, `recruitment_timestamp`, `crew_role`, `loyalty`, `morale`, `ownership_status`. It is the **authoritative** source of truth.
- At most one row per `npc_id` in the ownership record. At most one owning player per NPC.
- The shared NPC world state (Layer 3a) holds `is_recruited`, derived from the ownership record (`ownership_status == "recruited"`).
- The player-NPC relationship record (Layer 3b) does NOT control ownership. A high relationship with an NPC does not grant recruitment rights if the ownership record shows another player owns the NPC.
- Ownership is enforced server-side; clients cannot bypass by spawning their own copy of the NPC.

## 4. How ownership is checked (proposed)

On every recruitment attempt, the server:
1. Validates the requesting player's eligibility (career, skill, reputation, relationship, schedule, location).
2. Reads the ownership record for the target `npc_id`.
3. If no ownership row exists (`ownership_status == "available"` or no row): the NPC is recruitable. Proceed to the recruitment check (accept / decline / ask_for_time).
4. If an ownership row exists with `ownership_status == "recruited"` and `owning_player_id != requesting_player_id`: the NPC is already in another player's crew. Return `unavailable`.
5. If an ownership row exists with `ownership_status == "recruited"` and `owning_player_id == requesting_player_id`: the NPC is already in this player's crew. Return `already_recruited`.
6. If an ownership row exists with `ownership_status == "departed"`: the NPC has previously left a crew. Re-evaluate eligibility fresh (previous recruitment does not grant automatic re-recruitment).

## 5. How simultaneous recruitment attempts are serialized (proposed)

Recruitment is an atomic server operation:

1. Player A and Player B both approach the same eligible NPC at the same time.
2. The server receives both requests and serializes them (first valid request wins, determined by server arrival order and a deterministic tiebreak).
3. The first player to pass all eligibility checks AND find the ownership record available gets `accept`. The server writes the ownership row (`owning_player_id`, `recruitment_timestamp`, `crew_role`, `loyalty`, `morale`, `ownership_status = "recruited"`) and sets `is_recruited = true` in world state.
4. The second player's request is rejected with `unavailable` (NPC already recruited by the first player).
5. No partial state: either the full ownership write succeeds atomically or it does not happen.

## 6. How ownership is released after voluntary departure (proposed)

When a recruited NPC voluntarily departs (morale ≤ 20 sustained, relationship ≤ -40 with the owning player, betrayal outcome, or the NPC otherwise chooses to leave):

1. The server determines departure is warranted through the NPC decision process (warning stages, repair opportunity, NPC requests — see `PIMP_001_NPC_SCHEDULES_AND_RELATIONSHIPS.md`).
2. The server clears the ownership row: sets `ownership_status = "departed"`, retains `owning_player_id` and `recruitment_timestamp` as history, and sets `loyalty`/`morale` to neutral values.
3. The server sets `is_recruited = false` in the shared NPC world state (Layer 3a).
4. The NPC resumes their normal schedule at their location and becomes available for recruitment again.
5. The owning player's relationship record (Layer 3b) retains the `departed` event in `player_memories` and reflects the reduced loyalty/morale.

## 7. How the NPC becomes available again (proposed)

After departure:
1. `ownership_status` = `departed` (historical row retained, not deleted).
2. `is_recruited` = `false` in world state.
3. The NPC resumes their scheduled world location and availability.
4. Any eligible player (including the previous owner, after relationship repair) may attempt recruitment again.
5. Recruitment requirements apply fresh; previous recruitment does not grant automatic re-recruitment or a reduced threshold (re-recruitment restrictions are proposed, see Section 9).

## 8. Durability: disconnects, server restarts, player inactivity (proposed)

- **Disconnects:** If the owning player disconnects, the ownership row persists. The NPC remains in that player's crew (`ownership_status = "recruited"`, `is_recruited = true`). Other players still see the NPC as unavailable.
- **Server restarts:** Ownership rows are persisted in Gateway persistence (single-writer SQLite WAL `FULL`) and survive restarts. On restart, the server reloads ownership state from persistence; `is_recruited` in world state is reconciled from the ownership record.
- **Player inactivity:** Ownership does not lapse due to player inactivity alone. A recruited NPC remains with the crew until voluntary departure occurs through the relationship/decision process. Inactivity may affect morale through the normal relationship decay process (proposed), but does not automatically release ownership.
- **Atomicity:** All ownership writes (recruit, release, departure) are single-server-transaction operations. The server is the sole writer; clients never write ownership state.

## 9. Recruitment scenarios (proposed)

### Scenario 1 — Player A recruits Jessie

1. Player A approaches Jessie (`recruit_jessie_01`) at `loc_club_velvet_rail`.
2. Server validates Player A's eligibility: relationship ≥ 15, reputation ≥ 5, game ≥ 15 or mouthpiece ≥ 20, Jessie present (scheduled).
3. Server checks ownership record: no row for Jessie → available.
4. Server resolves recruitment check: `accept`.
5. Server writes ownership row: `owning_player_id = player_a`, `recruitment_timestamp`, `crew_role = "earner"`, `loyalty`, `morale`, `ownership_status = "recruited"`. Sets `is_recruited = true` in world state.
6. Jessie becomes a crew earner for Player A.
7. Player B approaching Jessie now finds `ownership_status = "recruited"`, `owning_player_id = player_a` → returns `unavailable`.

### Scenario 2 — Player B later approaches Jessie (already recruited by Player A)

1. Player B approaches Jessie.
2. Server checks ownership record: `owning_player_id = player_a`, `ownership_status = "recruited"`.
3. Server returns `unavailable`. Jessie remains with Player A's crew. Player B's relationship with Jessie is unaffected (per-player record).

### Scenario 3 — Player A loses Jessie's loyalty (voluntary departure)

1. Jessie's loyalty to Player A drops through the decision process (morale ≤ 20 sustained, relationship ≤ -40, or betrayal).
2. Warning stages and repair opportunity are offered (see `PIMP_001_NPC_SCHEDULES_AND_RELATIONSHIPS.md`).
3. If not repaired, the NPC voluntarily departs.
4. Server sets `ownership_status = "departed"` (history retained), `is_recruited = false` in world state.
5. Jessie becomes available for recruitment again.

### Scenario 4 — Jessie becomes available again after departure

1. After departure, `ownership_status = "departed"`, `is_recruited = false`.
2. Jessie resumes normal schedule at her location.
3. Any eligible player may attempt recruitment again; requirements apply fresh.

### Scenario 5 — A recruited NPC is temporarily unavailable

1. A recruited NPC is off-schedule or at a location where the player is not present.
2. The player cannot interact until the NPC's schedule block activates at an accessible location.
3. Recruitment attempts return `unavailable` with a message indicating when the NPC will be available.
4. No relationship change occurs.

### Scenario 6 — Multiple players attempt recruitment simultaneously

1. Player A and Player B both approach the same eligible NPC at the same time.
2. The server serializes requests (first valid request wins).
3. First player to pass eligibility and find ownership available gets `accept`; ownership row written atomically.
4. Second player rejected with `unavailable`.

## 10. Duplicate crew prevention (proposed)

- The server owns exactly one instance of each persistent NPC per shard.
- The ownership record is the single source of truth for crew ownership.
- Client spawn requests for world NPC IDs are rejected; clients cannot spawn their own copy of a recruitable NPC.
- Recruitment ownership is checked at every recruitment attempt, not just at initiation.
- `is_recruited` in world state is derived from, and always consistent with, the ownership record.

## 11. Availability when another player has recruited the NPC (proposed)

- When `ownership_status = "recruited"` with another player as owner, the NPC is shown as "with [crew]" or "unavailable" to other players.
- The recruited NPC remains visible in the world (at their scheduled location) but is not a recruitment target.
- Other players may still interact socially (casual conversation, information sharing) subject to their own relationship with the NPC, unless the NPC is occupied with crew duties.

## 12. Persistent relationship consequences (proposed)

- Recruitment and departure are persistent events recorded in `player_memories` (Table 3) and `world_events` (Table 2).
- A player who loses a crew NPC may face higher recruitment thresholds or decline reasons if they attempt to re-recruit the same NPC later (proposed restriction, not finalized).
- Declined recruitment imposes a cooldown before retry (relationship repair + time).

## 13. Voluntary, consensual, non-explicit (re-affirmed)

- Recruitment is always voluntary; NPCs can decline or ask for time.
- No NPC is forced into a crew.
- Departure is voluntary (NPC chooses to leave), not server-forced removal.
- All interactions remain adult, voluntary, consensual, and non-explicit.

## 14. Assumptions requiring owner approval

- Atomic serialization of simultaneous recruitment attempts is unapproved.
- Whether `recruited_by` is stored in the relationship record, the ownership index, or both is unapproved.
- Re-recruitment thresholds after departure are unapproved.
- Cooldown periods after declined recruitment are unapproved.
- Whether a recruited NPC remains socially available to non-owning players is unapproved.
- Whether ownership lapses after extended player inactivity is unapproved (proposed: it does not).
