# PIMP-001 RECRUITMENT OWNERSHIP RULES

**Status:** Proposed design documentation (pending owner approval)
**Career scope:** Pimp (career 1 of 8)
**Branch/commit:** `kilo/location-001` @ `e348dcb`
**Revision:** R2 — new document, recruitment ownership and duplicate prevention

## 1. Purpose

Defines recruitment ownership rules for Pimp NPCs. Recruitment is a server-mediated, voluntary process. One world NPC can be recruited by at most one player crew. This document covers the scenarios where multiple players interact with the same recruitable NPC, including simultaneous attempts, crew loss, and re-availability.

## 2. Established context

- Recruitment depends on player Game, Mouthpiece, reputation, relationship, and circumstances — never automatic.
- NPCs may `accept`, `decline`, or `ask_for_time`.
- One shared NPC instance per shard; per-player relationship records (`PIMP_001_NPC_RELATIONSHIP_DATA_MODEL.md`).
- No production gameplay code; documentation only.
- All interactions adult, voluntary, consensual, non-explicit. No trafficking, coercion, forced recruitment, or underage characters.

## 3. Ownership model (proposed)

- Each persistent NPC has a `recruited_by` field (player ID or null) in the per-player relationship record and a dedicated recruitment ownership index.
- At most one player crew may recruit a given NPC.
- Once `recruited_by` is set, the NPC belongs to that player's crew and is unavailable for recruitment by other players.
- Ownership is enforced server-side; clients cannot bypass by spawning their own copy of the NPC.

## 4. Recruitment scenarios (proposed)

### Scenario 1 — Player A recruits Jessie

1. Player A approaches Jessie (`recruit_jessie_01`) at `loc_club_velvet_rail`.
2. Server validates Player A's eligibility: relationship ≥ 15, reputation ≥ 5, game ≥ 15 or mouthpiece ≥ 20, Jessie present (scheduled).
3. Server resolves recruitment check: `accept`.
4. Server sets `recruited_by = player_a` on Jessie's ownership record and updates Player A's relationship record with Jessie (loyalty initialized).
5. Jessie becomes a crew earner for Player A.
6. Player B approaching Jessie now sees `recruited_by = player_a` and Jessie is unavailable for recruitment.

### Scenario 2 — Player B later approaches Jessie (already recruited by Player A)

1. Player B approaches Jessie.
2. Server checks `recruited_by` = `player_a` (not null, not Player B).
3. Server returns `unavailable` (or `decline` if Jessie is loyal to Player A's crew).
4. Jessie remains with Player A's crew. Player B's relationship with Jessie is unaffected (per-player record).

### Scenario 3 — Player A loses Jessie's loyalty

1. Jessie's loyalty to Player A drops (morale ≤ 20 sustained, relationship ≤ -40, or betrayal outcome).
2. Server triggers voluntary departure: Jessie leaves Player A's crew.
3. Server clears `recruited_by` on Jessie's ownership record.
4. Jessie returns to independent status and becomes available for recruitment again.
5. Player A's relationship record with Jessie reflects departure (loyalty reset, persistent event `departed` appended).

### Scenario 4 — Jessie leaves Player A's crew and becomes available again

1. After departure (Scenario 3), `recruited_by = null`.
2. Jessie resumes her normal schedule at her location.
3. Any eligible player (including Player A, after relationship repair) may attempt recruitment again.
4. Recruitment requirements apply fresh; previous recruitment does not grant automatic re-recruitment.

### Scenario 5 — A recruited NPC is temporarily unavailable

1. A recruited NPC is off-schedule or at a location where the player is not present.
2. The player cannot interact with the NPC until the NPC's schedule block activates at an accessible location.
3. Recruitment attempts return `unavailable` with a message indicating when the NPC will be available.
4. No relationship change occurs.

### Scenario 6 — Multiple players attempt recruitment simultaneously

1. Player A and Player B both approach the same eligible NPC at the same time.
2. The server serializes the recruitment requests (first valid request wins).
3. The first player to pass all eligibility checks and receive `accept` gets `recruited_by` set to their player ID.
4. The second player's request is rejected with `unavailable` (NPC already recruited).
5. No partial state: recruitment is an atomic server operation.

## 5. Duplicate crew prevention (proposed)

- The server owns exactly one instance of each persistent NPC per shard.
- `recruited_by` is the single source of truth for crew ownership.
- Client spawn requests for world NPC IDs are rejected; clients cannot spawn their own copy of a recruitable NPC.
- Recruitment ownership is checked at every recruitment attempt, not just at initiation.

## 6. Availability when another player has recruited the NPC

- When `recruited_by` is set to another player, the NPC is shown as "with [crew]" or "unavailable" to other players.
- The recruited NPC remains visible in the world (at her scheduled location) but is not a recruitment target.
- Other players may still interact with the NPC socially (casual conversation, information sharing) subject to their own relationship with the NPC, unless the NPC is occupied with crew duties.

## 7. Persistent relationship consequences (proposed)

- Recruitment and departure are persistent events recorded in `persistent_events` (Table 2 of the relationship data model).
- A player who loses a crew NPC may face higher recruitment thresholds or decline reasons if they attempt to re-recruit the same NPC later.
- Declined recruitment imposes a cooldown before retry (relationship repair + time).

## 8. Voluntary, consensual, non-explicit (re-affirmed)

- Recruitment is always voluntary; NPCs can decline or ask for time.
- No NPC is forced into a crew.
- Departure is voluntary (NPC chooses to leave), not server-forced removal.
- All interactions remain adult, voluntary, consensual, and non-explicit.

## 9. Assumptions requiring owner approval

- Atomic serialization of simultaneous recruitment attempts is unapproved.
- Whether `recruited_by` is stored in the relationship record, the ownership index, or both is unapproved.
- Re-recruitment thresholds after departure are unapproved.
- Cooldown periods after declined recruitment are unapproved.
- Whether a recruited NPC remains socially available to non-owning players is unapproved.
