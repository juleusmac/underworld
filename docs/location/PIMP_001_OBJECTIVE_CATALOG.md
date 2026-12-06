# PIMP-001 OBJECTIVE CATALOG

**Status:** Proposed design documentation (pending owner approval)
**Career scope:** Pimp (career 1 of 8)
**Branch/commit:** `kilo/location-001` @ `e348dcb`

## 1. Purpose

Catalogs Pimp objectives that originate from locations and NPCs. Each objective has a starting NPC, location, eligibility requirements, steps, completion conditions, rewards, and failure conditions. Objectives use the Game/Mouthpiece skill and relationship systems and are time-based with multiple interactions. All objectives are built on the `SHARED_OBJECTIVE_FRAMEWORK.md` so they can be reused by future careers.

## 2. Established context

- Objectives are server-authoritative; progress and completion are stored server-side.
- The shared objective framework defines reusable families; Pimp supplies career-specific skills, reputation, dialogue, rewards, and failures.
- No production gameplay code; documentation only.
- All interactions adult, voluntary, consensual, non-explicit; no trafficking, coercion, forced recruitment, or underage characters.

## 3. Objective data schema (proposed)

| Field | Type | Description |
|---|---|---|
| `id` | String | Stable objective key |
| `display_name` | String | Human-readable title |
| `family` | String | Shared objective family (see `SHARED_OBJECTIVE_FRAMEWORK.md`) |
| `starting_npc` | String | NPC ID that offers the objective |
| `location` | String | Location ID where the objective begins |
| `career` | String | `pimp` (or `shared` for cross-career) |
| `eligibility` | Dictionary | Requirements (career, skill, reputation, relationship, schedule, location) |
| `steps` | Array[Dictionary] | Ordered steps; each with action, NPC, location, condition |
| `completion` | Dictionary | Completion conditions and verification |
| `rewards` | Dictionary | Reputation, relationship, money, items, unlocks |
| `failure_conditions` | Array[String] | Conditions that fail the objective |
| `time_limit` | int or null | Seconds or null for no limit |
| `repeatable` | bool | Whether the objective can be repeated |
| `cooldown` | int or null | Seconds before repeatable |

## 4. Objective families used by Pimp (mapped to shared framework)

| Family | Shared framework role | Pimp use |
|---|---|---|
| `relationship_networking` | Build and maintain contacts | Recruitment, client relationships, crew management |
| `negotiation_contracts` | Reach agreements | Client deals, business terms, private meetings |
| `investigation_info_gathering` | Uncover information | Informant tips, rival intelligence, location secrets |
| `business_management` | Run operations | Crew earnings, venue management, business dev |
| `contact_recruitment` | Bring people into the crew | Recruiting potential recruits |

## 5. Proposed objective catalog

| Objective ID | Display name | Starting NPC | Location | Family | Summary |
|---|---|---|---|---|---|
| `obj_recruit_lola` | A New Voice | `performer_lola_01` | `loc_venue_grand_orpheum` | `contact_recruitment` | Recruit Lola Monroe as a crew performer/earner. Multi-step: meet, build relationship, audition conversation, recruitment check. |
| `obj_recruit_jessie` | Fresh Start | `recruit_jessie_01` | `loc_club_velvet_rail` | `contact_recruitment` | Recruit Jessie at the neighborhood club. Relationship and skill gates apply. |
| `obj_madam_access` | The Madam's Ear | `madam_rosalie_01` | `loc_club_velvet_rail` | `relationship_networking` | Build trust with Rosalie DuVall to unlock venue access and recruitment referrals. |
| `obj_informant_tip` | Word on the Street | `informant_miles_01` | `loc_gathering_the_stoop` | `investigation_info_gathering` | Purchase or trade for street intelligence from Miles Crowe. |
| `obj_client_dinner` | Dinner with Eleanor | `client_eleanor_01` | `loc_restaurant_fiori` | `relationship_networking` | Maintain a recurring client relationship over dinner. |
| `obj_business_supply` | Stock the Shelves | `business_contact_dora_01` | `loc_storefront_vance_goods` | `business_management` | Arrange supply terms with Dora Vance for crew operations. |
| `obj_private_meet` | Behind Closed Doors | `client_eleanor_01` | `loc_private_whisper_room` | `negotiation_contracts` | Private negotiation at the Whisper Room. Trust-gated. |
| `obj_rival_watch` | Watching Deacon | `bartender_sam_01` | `loc_bar_the_rusty_nail` | `investigation_info_gathering` | Learn about rival Deacon's movements from Sam the bartender. |
| `obj_crew_earnings` | Crew Payouts | `madam_rosalie_01` | `loc_club_velvet_rail` | `business_management` | Manage crew earner schedules and payouts. |
| `obj_venue_booking` | Booking the Orpheum | `madam_rosalie_01` | `loc_venue_grand_orpheum` | `business_management` | Negotiate a booking/performance arrangement at the upscale venue. |

## 6. Example objective detail: `obj_recruit_lola`

- **Family:** `contact_recruitment`
- **Starting NPC:** `performer_lola_01`
- **Location:** `loc_venue_grand_orpheum`
- **Eligibility:** career `pimp`; Game ≥ 20 or Mouthpiece ≥ 20; reputation ≥ 5; relationship with Lola ≥ 10; Lola present (evening schedule).
- **Steps:**
  1. Approach Lola at the Grand Orpheum (evening). Conversation: introduce self.
  2. Build relationship through repeated social interactions (relationship ≥ 25).
  3. Audition conversation: use Game or Mouthpiece to impress.
  4. Recruitment check: server resolves accept / decline / ask_for_time.
- **Completion:** Lola accepts and joins crew as earner.
- **Rewards:** reputation +10, relationship with Lola locked, new crew earner, side objective unlock.
- **Failure:** Lola declines; retry after relationship repair and cooldown.
- **Time limit:** none.
- **Repeatable:** no (one recruitment per NPC).

## 7. Recruitment as an objective (proposed)

Recruitment is modeled as a `contact_recruitment` objective, not an automatic button press. It depends on Game, Mouthpiece, reputation, relationship, and circumstances. Outcomes: accept, decline, ask_for_time, unavailable. Recruited NPCs become crew earners with individual loyalty, morale, preferences, skills, and progression; they can leave if relationships deteriorate.

## 8. Time-based and multi-interaction design (proposed)

- Objectives unfold over multiple player-NPC interactions across sessions.
- Some steps are gated by NPC schedule (e.g. Lola only at the Orpheum in the evening).
- Relationship and trust gains are incremental; no single interaction maxes a relationship.
- Cooldowns prevent spam; `ask_for_time` enforces a wait before retry.

## 9. Rewards and consequences (proposed)

- **Rewards:** reputation, relationship points, money, crew access, new conversation topics, side objectives, location access.
- **Consequences:** failed negotiations reduce relationship/trust; declined recruitment imposes a cooldown; poor crew morale risks departure.
- All consequences are voluntary and non-explicit.

## 10. Assumptions requiring owner approval

- All objective IDs, names, skill thresholds, reputation requirements, relationship values, rewards, cooldowns, and time limits are proposed and not yet approved.
- The exact step structure and family mapping are unapproved.
- Whether objectives are repeatable and their cooldowns are unapproved.
