# SHARED OBJECTIVE FRAMEWORK

**Status:** Proposed design documentation (pending owner approval)
**Career scope:** All 8 careers (Pimp is career 1)
**Branch/commit:** `kilo/location-001` @ `e348dcb`

## 1. Purpose

Defines a single, reusable objective framework shared by all eight careers. The same club, hotel, restaurant, apartment building, or neighborhood gathering place supports different interactions depending on the player's career, skills, reputation, and relationships. This framework is intentionally not duplicated per career: there is one implementation of relationship-building, negotiation, investigation, business management, and recruitment, with career-specific variations supplied as data.

## 2. Established context

- Eight careers total; Pimp is the first and only career in scope for LOCATION-001.
- Server-authoritative objectives; progress stored server-side in Gateway persistence.
- Locations and NPCs are shared where appropriate (`SHARED_LOCATION_AND_NPC_REGISTRY.md`).
- No production gameplay code; documentation only.

## 3. Objective families (one implementation each)

| Family | Purpose | Core interactions | Career variations |
|---|---|---|---|
| `relationship_networking` | Build and maintain contacts | Meet, converse, favor, follow-up | Skills: Game/Mouthpiece/etc.; dialogue and rewards per career |
| `negotiation_contracts` | Reach agreements | Offer, counter, terms, sign | Contract type and stakes per career |
| `investigation_info_gathering` | Uncover information | Ask, observe, trade, verify | Information domain per career |
| `business_management` | Run operations | Schedule, assign, collect, reinvest | Business type and earners per career |
| `contact_recruitment` | Bring people into the crew | Approach, build trust, recruit check | Eligible NPC pool and requirements per career |

## 4. Shared objective template (proposed)

| Field | Type | Description |
|---|---|---|
| `id` | String | Stable objective key |
| `family` | String | One of the five families above |
| `career` | String | Owning career, or `shared` |
| `display_name` | String | Title |
| `starting_npc` | String | NPC offering the objective |
| `location` | String | Location where it begins |
| `eligibility` | Dictionary | Career, skills, reputation, relationship, schedule, location |
| `steps` | Array[Dictionary] | Ordered steps; each: action, NPC, location, condition, skill check |
| `completion` | Dictionary | Completion conditions |
| `rewards` | Dictionary | Reputation, relationship, money, unlocks |
| `failure_conditions` | Array[String] |
| `time_limit` | int or null |
| `repeatable` | bool |
| `cooldown` | int or null |

## 5. How careers vary the same framework

The framework code is shared; the following are supplied as career data, not new code:

- **Eligibility skills:** Pimp uses Game and Mouthpiece. Other careers use their own career skills.
- **Reputation gates:** Per-career reputation thresholds.
- **Dialogue:** Career-specific tone and topics (Pimp: discreet, business-leaning; others differ).
- **Rewards:** Career-appropriate unlocks (Pimp: crew earners, venue access).
- **NPC pool:** Each career recruits from its own eligible NPC subset.
- **Location access:** The same venue offers different interactions by career.

## 6. Example: recruitment objective across careers

The `contact_recruitment` family is implemented once. For Pimp:
- Eligible NPCs: `potential_recruit` and conditionally `club_owner_manager` adults.
- Skill checks: Game and/or Mouthpiece.
- Outcome: accept / decline / ask_for_time / unavailable.
- Result: NPC becomes a crew earner.

A future career reuses the same `contact_recruitment` implementation with its own eligible NPC pool, skills, and career-appropriate outcome semantics. No second recruitment system is built.

## 7. Server authority and persistence (proposed)

- Objective offer, acceptance, step progress, and completion are resolved on the server.
- Clients receive objective state via replication; clients never authorize completion.
- Progress is written to persistence on state changes (not per-frame).
- One authoritative instance per objective per player (or shared, per design).

## 8. Multiplayer considerations (summary)

- Shared objectives may be offered to multiple players; player-specific objectives are tracked per player-NPC pair.
- Duplicate reward prevention: each objective instance awards once per qualifying player.
- Conflict resolution: if two players act on the same NPC/objective, the server serializes and the first valid action wins; the second is informed.
- Full detail: `LOCATION_001_MULTIPLAYER_AND_PERFORMANCE.md`.

## 9. Deliberately out of scope

- This document does not build eight separate objective systems.
- Non-Pimp careers are not designed or implemented here.
- No production gameplay code.

## 10. Assumptions requiring owner approval

- The five-family set and their exact roles are unapproved.
- Whether `shared` career-tagged objectives are allowed is unapproved.
- Eligibility skill mapping per career is unapproved.
