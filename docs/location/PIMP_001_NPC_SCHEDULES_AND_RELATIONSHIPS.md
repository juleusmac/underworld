# PIMP-001 NPC SCHEDULES AND RELATIONSHIPS

**Status:** Proposed design documentation (pending owner approval)
**Career scope:** Pimp (career 1 of 8)
**Branch/commit:** `kilo/location-001` @ `e348dcb`

## 1. Purpose

Defines NPC schedules (time-of-day / weekday), trust and reputation gates, relationship consequences, persistence classes, and the voluntary recruitment outcome model (accept / decline / ask for time / leave). This document supports `PIMP_001_NPC_DIRECTORY.md`, `PIMP_001_OBJECTIVE_CATALOG.md`, and `PIMP_001_NPC_ROSTER_PROPOSAL.md`.

## 2. Established context

- Server-authoritative schedules and relationship state.
- Persistent NPCs are simulated and saved; ambient NPCs are lightweight and non-persistent.
- Recruitment is voluntary: NPCs can accept, decline, or ask for time. Recruited NPCs can leave if relationships deteriorate.
- All interactions adult, voluntary, consensual, non-explicit; no trafficking, coercion, forced recruitment, or underage characters.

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

Each block maps to a location ID or `null` (off-duty/unavailable). Example:

```gd
# Proposed example only — not approved values
{
	0: { "early_morning": null, "morning": "loc_storefront_vance_goods", "midday": "loc_restaurant_fiori", "afternoon": "loc_storefront_vance_goods", "early_evening": null, "evening": null, "late_night": null, "overnight": null },
	1: { ... },
	...
}
```

## 4. Availability classes (proposed)

| Class | Meaning |
|---|---|
| `always` | NPC present during all operating hours of primary location |
| `scheduled` | NPC present only at scheduled blocks |
| `appointment` | NPC available only by player appointment |
| `rare` | NPC appears infrequently; random or event-driven |

## 5. Trust, reputation, and relationship model (proposed)

All values are integers on a -100..100 scale unless noted, tracked server-side per player-NPC pair.

- `relationship` — Current player-NPC relationship. Starts at `starting_relationship`. Modified by interactions, objectives, gifts, slights, and time.
- `trust` — Trust in the player. Gates sensitive information, recruitment, and private meetings. Built slowly, damaged quickly.
- `loyalty` — Loyalty of a recruited crew NPC to the player. High loyalty resists rival poaching and morale drops.
- `morale` — Current morale of a crew NPC. Low morale reduces earnings and can trigger departure.
- `reputation` — NPC's standing in the community (NPC-owned, not player-owned). Affects who will speak to the player and access gates.

### Gates (proposed thresholds)

| Interaction | Minimum trust | Minimum relationship | Minimum reputation |
|---|---|---|---|
| Casual conversation | 0 | -20 | 0 |
| Share information | 20 | 0 | 0 |
| Negotiation / contract | 30 | 10 | 5 |
| Recruitment attempt | 40 | 25 | 10 |
| Private meeting | 50 | 40 | 15 |
| Crew management / earner setup | 40 | 30 | 10 |

## 6. Relationship consequences (proposed)

Positive outcomes raise relationship/trust/loyalty and unlock new conversation topics, side objectives, recruitment eligibility, and access. Negative outcomes (slights, failed negotiations, ignoring the NPC, rival poaching) lower them and can close opportunities.

- Relationship ≥ +50: NPC offers side objectives voluntarily.
- Relationship ≥ +75: NPC prioritizes player; recruitment most likely to succeed.
- Relationship ≤ -30: NPC refuses most interactions.
- Relationship ≤ -60: NPC may ask the player to leave a location or report to a rival.
- Crew NPC morale ≤ 20: risk of departure (see Section 8).

## 7. Recruitment outcomes (proposed)

When a player attempts recruitment of an eligible adult NPC, the server resolves one of four outcomes:

| Outcome | Meaning | Follow-up |
|---|---|---|
| `accept` | NPC voluntarily joins the crew | NPC becomes crew/earner; relationship locked; schedule shifts to crew duties |
| `decline` | NPC declines recruitment | Relationship modestly reduced; retry only after relationship repair and time |
| `ask_for_time` | NPC needs more time / consideration | Relationship unchanged; player may return after a cooldown period |
| `unavailable` | NPC not present / wrong schedule / not eligible | No relationship change; player told when NPC will be available |

Recruitment is never automatic. It depends on Game, Mouthpiece, reputation, relationship, and circumstances.

## 8. Crew departure conditions (proposed)

A recruited NPC may leave the crew when any of the following holds:

- Morale ≤ 20 for a sustained period.
- Relationship with player ≤ -40.
- Trust ≤ 10 and a rival makes a competing offer.
- A side objective involving the NPC ends in a betrayal outcome.
- The player repeatedly ignores the NPC's scheduled availability.

Departure is voluntary (NPC chooses to leave), not forced by the server. On departure, the NPC returns to independent status and is no longer an earner.

## 9. Persistence classes (proposed)

| Class | Simulated | Saved | Replicated | Notes |
|---|---|---|---|---|
| `persistent` | Always (server) | Yes | Yes | Named NPCs; relationships, schedules, crew status persist |
| `ambient` | Near players only | No | Limited | Background; no relationships; respawns as needed |

## 10. Multiplayer behavior (summary)

- Persistent NPCs are server-owned; one instance per shard. Players cannot each spawn their own copy.
- Relationship state is per player-NPC pair and stored in the Gateway persistence layer.
- Schedule updates run on the server; clients see the NPC at the scheduled location.
- Full detail: `LOCATION_001_MULTIPLAYER_AND_PERFORMANCE.md`.

## 11. Assumptions requiring owner approval

- All trust/relationship/reputation thresholds are unapproved.
- Schedule blocks, hours, and availability classes are unapproved.
- Departure conditions and morale mechanics are unapproved.
- Recruitment outcome cooldown periods are unapproved.
