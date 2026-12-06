# PIMP-001 NPC SCHEDULES AND RELATIONSHIPS

**Status:** Proposed design documentation (pending owner approval)
**Career scope:** Pimp (career 1 of 8)
**Branch/commit:** `kilo/location-001` @ `e348dcb`
**Revision:** R2 — per-player relationship records, server-authoritative

## 1. Purpose

Defines NPC schedules (time-of-day / weekday), trust and reputation gates, relationship consequences, persistence classes, and the voluntary recruitment outcome model (accept / decline / ask for time / leave). Revision 2 corrects the relationship model: one shared NPC identity with separate per-player trust and relationship records, stored server-side. A player's relationship with an NPC never overwrites another player's relationship.

## 2. Established context

- Server-authoritative schedules and relationship state.
- Persistent NPCs are simulated and saved; ambient NPCs are lightweight and non-persistent.
- Recruitment is voluntary: NPCs can accept, decline, or ask for time. Recruited NPCs can leave if relationships deteriorate.
- All interactions adult, voluntary, consensual, non-explicit; no trafficking, coercion, forced recruitment, or underage characters.
- `npc_builder.gd` is unchanged; it does not read relationship state.

## 3. Schedule model (proposed)

Each persistent NPC has a `schedule` Dictionary keyed by weekday (0=Mon..6=Sun), each holding time-of-day blocks:

| Time block | Hours (approximate) | Typical use |
|---|---|---|
| `early_morning` | 06:00–09:00 | Opening, setup, private business |
| `morning` | 09:00–12:00 | Business hours, storefronts, offices |
| `midday` | 12:00–15:00 | Lunch, restaurants, meetings |
| `afternoon` | 15:00–18:00 | Business, errands, personal time |
| `early_evening` | 18:00–21:00 | Doors open, clubs, bars, restaurants |
| `evening` | 21:00–00:00 | Peak nightlife, clubs, venues |
| `late_night` | 00:00–03:00 | After-hours, private meetings |
| `overnight` | 03:00–06:00 | Closed, rest, minimal staff |

Each block maps to a location ID or `null` (off-duty/unavailable).

## 4. Availability classes (proposed)

| Class | Meaning |
|---|---|
| `always` | NPC present during all operating hours of primary location |
| `scheduled` | NPC present only at scheduled blocks |
| `appointment` | NPC available only by player appointment |
| `rare` | NPC appears infrequently; random or event-driven |

## 5. Per-player relationship model (R2 correction)

Relationship state is **per player-NPC pair**, stored server-side in Gateway persistence (Layer 3). One shared NPC identity exists per shard; each player has an independent relationship record with that NPC.

| Field | Type | Scope | Description |
|---|---|---|---|
| `player_id` | String | per player | Player identifier |
| `npc_id` | String | per player-NPC pair | Shared NPC identity |
| `trust` | int | per player-NPC pair | Player-specific trust 0..100 |
| `relationship` | int | per player-NPC pair | Player-specific relationship -100..100 |
| `loyalty` | int | per player-NPC pair | Loyalty to this player's crew |
| `morale` | int | per player-NPC pair | Current morale 0..100 (crew NPCs) |
| `recruited_by` | String or null | per player-NPC pair | Player ID who recruited this NPC |
| `current_location` | String or null | per player-NPC pair | NPC's current location |
| `schedule_state` | String | per player-NPC pair | Current schedule block |
| `persistent_events` | Array[String] | per player-NPC pair | Event/memory IDs affecting the relationship |
| `last_interaction_at` | int | per player-NPC pair | Timestamp of last interaction |

**Key rule:** Player A's relationship with Lola Monroe does not affect Player B's relationship with Lola Monroe. Trust and relationship are tracked independently.

## 6. Trust, reputation, and relationship model (proposed)

Values are integers on a -100..100 scale unless noted, tracked server-side per player-NPC pair.

- `relationship` — Current player-NPC relationship. Starts at `starting_relationship`. Modified by interactions, objectives, and time.
- `trust` — Trust in the player. Gates sensitive information, recruitment, and private meetings. Built slowly, damaged quickly.
- `loyalty` — Loyalty of a recruited crew NPC to the recruiting player. High loyalty resists rival poaching and morale drops.
- `morale` — Current morale of a crew NPC. Low morale reduces earnings and can trigger departure.
- `reputation` — NPC's standing in the community (NPC-owned, shared across players, not player-specific). Affects who will speak to the player and access gates.

### Gates (proposed thresholds, per player-NPC pair)

| Interaction | Minimum trust | Minimum relationship | Minimum reputation |
|---|---|---|---|
| Casual conversation | 0 | -20 | 0 |
| Share information | 20 | 0 | 0 |
| Negotiation / contract | 30 | 10 | 5 |
| Recruitment attempt | 40 | 25 | 10 |
| Private meeting | 50 | 40 | 15 |
| Crew management / earner setup | 40 | 30 | 10 |

## 7. Relationship consequences (proposed)

Positive outcomes raise relationship/trust/loyalty and unlock new conversation topics, side objectives, recruitment eligibility, and access. Negative outcomes lower them and can close opportunities.

- Relationship ≥ +50: NPC offers side objectives voluntarily.
- Relationship ≥ +75: NPC prioritizes player; recruitment most likely to succeed.
- Relationship ≤ -30: NPC refuses most interactions.
- Relationship ≤ -60: NPC may ask the player to leave a location or report to a rival.
- Crew NPC morale ≤ 20: risk of departure (see Section 9).

## 8. Recruitment outcomes (proposed)

When a player attempts recruitment of an eligible adult NPC, the server resolves one of four outcomes:

| Outcome | Meaning | Follow-up |
|---|---|---|
| `accept` | NPC voluntarily joins the crew | NPC becomes crew/earner; `recruited_by` set to player |
| `decline` | NPC declines recruitment | Relationship modestly reduced; retry only after relationship repair and time |
| `ask_for_time` | NPC needs more time / consideration | Relationship unchanged; player may return after a cooldown |
| `unavailable` | NPC not present / wrong schedule / not eligible / already recruited | No relationship change |

Recruitment is never automatic. It depends on Game, Mouthpiece, reputation, relationship, and circumstances. Full ownership rules: `PIMP_001_RECRUITMENT_OWNERSHIP_RULES.md`.

## 9. Crew departure conditions (proposed)

A recruited NPC may leave the crew when any of the following holds (per recruiting player):

- Morale ≤ 20 for a sustained period.
- Relationship with recruiting player ≤ -40.
- Trust ≤ 10 and a rival makes a competing offer.
- A side objective involving the NPC ends in a betrayal outcome.
- The player repeatedly ignores the NPC's scheduled availability.

Departure is voluntary (NPC chooses to leave), not forced by the server. On departure, `recruited_by` is cleared and the NPC returns to independent status.

## 10. Persistence classes (proposed)

| Class | Simulated | Saved | Replicated | Notes |
|---|---|---|---|---|
| `persistent` | Always (server) | Yes | Yes | Named NPCs; relationships, schedules, crew status persist |
| `ambient` | Near players only | No | Limited | Background; no relationships; respawns as needed |

## 11. Multiplayer behavior (summary; full detail in `LOCATION_001_MULTIPLAYER_AND_PERFORMANCE.md`)

- Persistent NPCs are server-owned; one instance per shard.
- Relationship state is per player-NPC pair and stored in Gateway persistence.
- Schedule updates run on the server; clients see the NPC at the scheduled location.
- Recruitment ownership prevents duplicate crew recruitment (see `PIMP_001_RECRUITMENT_OWNERSHIP_RULES.md`).

## 12. Assumptions requiring owner approval

- All trust/relationship/reputation thresholds are unapproved.
- Schedule blocks, hours, and availability classes are unapproved.
- Departure conditions and morale mechanics are unapproved.
- Recruitment outcome cooldown periods are unapproved.
