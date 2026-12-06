# PIMP-001 NPC ROSTER PROPOSAL

**Status:** Proposed design documentation (pending owner approval)
**Career scope:** Pimp (career 1 of 8)
**Branch/commit:** `kilo/location-001` @ `e348dcb`
**Related:** `data/npcs/npc_builder.gd`, `data/vehicles/vehicle_roster.gd`, `data/vehicles/vehicle_builder.gd`

## 1. Purpose

Proposes a complete Pimp NPC roster and a `NpcRoster` data schema that matches the existing vehicle roster/builder architecture and satisfies the dependency expected by `data/npcs/npc_builder.gd` (`NpcRoster.NPCS`).

This document is **design only**. No runtime code is created or modified. `npc_builder.gd` is intentionally left unchanged. All NPC values herein are **proposed and pending owner approval**; none are approved.

## 2. Status legend

- `[ESTABLISHED]` — Verified in the audited repository state at `e348dcb` or fixed by assignment constraint. Not invented here.
- `[PROPOSED]` — Draft content requiring owner approval before implementation.

## 3. Established dependencies

### 3.1 What `npc_builder.gd` expects `[ESTABLISHED]`

`data/npcs/npc_builder.gd` (`class_name NpcBuilder`, extends `Node`) reads:

```
NpcRoster.NPCS : Dictionary
NpcRoster.NPCS.has(npc_key)          # key existence check
NpcRoster.NPCS[npc_key]              # returns a Dictionary
```

Each entry must supply, at minimum, the fields `npc_builder.gd` actually reads:

| Field | Type | Used by npc_builder | Notes |
|---|---|---|---|
| `display_name` | String | Yes | `npc.name = data["display_name"].replace(" ", "_")` |
| `height_m` | float | Yes | Capsule height |
| `colors` | Dictionary | Yes | `colors["skin"]`, `colors["hair"]`, `colors["jewelry_metal"]`, plus either `colors["dress"]` (build `boss_female_01`) or `colors["blazer"]`, `colors["blazer_embroidery"]`, `colors["fur_collar"]`, `colors["shirt"]`, `colors["trousers"]`, `colors["beard"]` (standard build) |

`npc_builder.gd` branches on `npc_key == "boss_female_01"` to choose the dress build vs the standard blazer build. This key-based branching is an established implementation detail the roster must accommodate.

### 3.2 Reference architecture: `VehicleRoster` `[ESTABLISHED]`

`data/vehicles/vehicle_roster.gd` (`class_name VehicleRoster`, extends `RefCounted`):

```gd
class_name VehicleRoster
extends RefCounted

const VEHICLES: Dictionary = {
    "<snake_case_key>": {
        "id": "<string>",
        "display_name": "<string>",
        ...typed sub-dictionaries...
    },
    ...
}
```

Conventions to mirror for `NpcRoster`:
- `class_name NpcRoster`, extends `RefCounted`.
- `const NPCS: Dictionary` keyed by stable snake_case NPC ID.
- Each value is a Dictionary with an `id` field matching its key.
- Nested typed sub-dictionaries for related data (colors, skills, schedule, etc.).
- Godot-native types: `String`, `float`, `int`, `bool`, `Vector3`, `Color`, `Array`, `Dictionary`.

### 3.3 Broken dependency `[ESTABLISHED]`

`data/npcs/npc_roster.gd` does **not** exist. Only `npc_roster.gd.uid` (`uid://bdu70ow4nawfv`) is present. `npc_builder.gd` asserts `NpcRoster.NPCS.has(npc_key)`, so any spawn attempt currently fails. This assignment proposes the roster data structure; implementation is deferred to owner approval.

## 4. Proposed `NpcRoster` data schema `[PROPOSED]`

The proposed `NpcS` dictionary merges the visual fields `npc_builder.gd` requires with the full gameplay data (schedules, relationships, skills, recruitment) the Pimp career needs. `npc_builder.gd` reads only the subset it needs; other systems read the rest.

### 4.1 Top-level

```gd
class_name NpcRoster
extends RefCounted

const NPCS: Dictionary = {
    "<npc_id>": { <NPC entry> },
    ...
}
```

### 4.2 Per-NPC entry schema `[PROPOSED]`

| Field | Type | Required | Source | Description |
|---|---|---|---|---|
| `id` | String | Yes | roster | Stable snake_case key, matches dictionary key |
| `display_name` | String | Yes | npc_builder | Human-readable name |
| `category` | String | Yes | roster | `potential_recruit`, `crew`, `independent_worker`, `recurring_client`, `club_owner_manager`, `bartender`, `business_contact`, `informant`, `rival`, `ambient` |
| `role` | String | Yes | roster | Career or civilian role (club manager, bartender, performer, ...) |
| `district` | String | Yes | roster | District key |
| `primary_location` | String | Yes | roster | Location ID where usually found |
| `secondary_location` | String | No | roster | Alternate location, or null |
| `height_m` | float | Yes | npc_builder | Capsule height in meters |
| `colors` | Dictionary | Yes | npc_builder | See 4.3 |
| `personality` | String | Yes | roster | Archetype (cautious, ambitious, loyal, guarded, ...) |
| `behavior` | String | Yes | roster | Short behavioral description |
| `skills` | Dictionary | Yes | roster | `{ "game": int, "mouthpiece": int, ... }` 0..100 |
| `attributes` | Dictionary | Yes | roster | `{ "discretion": int, "charisma": int, "reliability": int, "nerve": int }` 0..100 |
| `game_potential` | int | Yes | roster | Recruitment-relevant ceiling 0..100 |
| `mouthpiece_potential` | int | Yes | roster | Recruitment-relevant ceiling 0..100 |
| `starting_relationship` | int | Yes | roster | Initial player relationship -100..100 |
| `trust` | int | Yes | roster | Trust level 0..100 |
| `loyalty` | int | Yes | roster | Loyalty 0..100 (meaningful once recruited) |
| `morale` | int | Yes | roster | Current morale 0..100 |
| `reputation` | int | Yes | roster | Community reputation 0..100 (NPC-owned) |
| `schedule` | Dictionary | Yes | roster | Weekday → time block → location ID or null |
| `availability` | String | Yes | roster | `always`, `scheduled`, `appointment`, `rare` |
| `dialogue_personality` | String | Yes | roster | Conversation tone |
| `conversation_opportunities` | Array[String] | Yes | roster | Conversation topic IDs |
| `recruitment_eligibility` | Dictionary | Yes | roster | Whether recruitment can be attempted |
| `recruitment_requirements` | Dictionary | Yes | roster | Skill/rep/relationship/circumstance thresholds |
| `side_objectives` | Array[String] | Yes | roster | Side objective IDs involving this NPC |
| `relationship_progression` | Dictionary | Yes | roster | Relationship tiers and unlocks |
| `decline_reasons` | Array[String] | Yes | roster | Why the NPC might decline recruitment |
| `leave_conditions` | Array[String] | Yes | roster | Conditions under which the NPC leaves |
| `persistence` | String | Yes | roster | `persistent` or `ambient` |
| `multiplayer_behavior` | String | Yes | roster | `server_owned_shared` or `player_specific` |

### 4.3 `colors` sub-dictionary `[PROPOSED]`

Matches what `npc_builder.gd` reads:

| Key | Type | Notes |
|---|---|---|
| `skin` | Color | Required |
| `hair` | Color | Required |
| `jewelry_metal` | Color | Required |
| `dress` | Color | Required for `boss_female_01` build |
| `blazer` | Color | Required for standard build |
| `blazer_embroidery` | Color | Standard build |
| `fur_collar` | Color | Standard build |
| `shirt` | Color | Standard build |
| `trousers` | Color | Standard build |
| `beard` | Color | Standard build |

### 4.4 `skills` and `attributes` `[PROPOSED]`

`skills`: `{ "game": int, "mouthpiece": int, "discretion": int, "charisma": int, "reliability": int, "nerve": int }`, each 0..100.

`attributes`: same scale; flavor and gate inputs.

### 4.5 `schedule` `[PROPOSED]`

```gd
{
    0: { "early_morning": "loc_x", "morning": "loc_x", ..., "overnight": null },  # Monday
    1: { ... },  # Tuesday
    ...
    6: { ... }   # Sunday
}
```
Time blocks: `early_morning`, `morning`, `midday`, `afternoon`, `early_evening`, `evening`, `late_night`, `overnight`. Value is a location ID or `null` (off-duty).

### 4.6 `recruitment_requirements` `[PROPOSED]`

| Field | Type | Description |
|---|---|---|
| `min_game` | int | Minimum player Game |
| `min_mouthpiece` | int | Minimum player Mouthpiece |
| `min_reputation` | int | Minimum player reputation |
| `min_relationship` | int | Minimum player-NPC relationship |
| `required_availability` | String | e.g. `scheduled` |
| `circumstances` | Array[String] | Required situation flags |

### 4.7 `relationship_progression` `[PROPOSED]`

Tiers keyed by relationship range with unlocks (conversation topics, side objectives, recruitment eligibility, access).

## 5. Compatibility findings `[PROPOSED]`

| Concern | Finding |
|---|---|
| `npc_builder.gd` reads `NpcRoster.NPCS` | Satisfied: proposed `const NPCS: Dictionary` on `class_name NpcRoster extends RefCounted`. |
| `npc_builder.gd` reads `display_name`, `height_m`, `colors` | Satisfied: all three are required fields in the proposed entry schema. |
| `npc_builder.gd` branches on `npc_key == "boss_female_01"` | The roster must support a `boss_female_01`-style entry with `colors["dress"]` and standard entries with `colors["blazer"]`/etc. No NPC in the proposed roster uses key `boss_female_01`; if one is added later, it must supply the dress colors. |
| Vehicle roster convention (`class_name X extends RefCounted`, `const VEHICLES: Dictionary`) | Mirrored exactly for `NpcRoster.NPCS`. |
| `test_vehicle_roster.gd` pattern (checks `.has(k)` and required fields) | A future `test_npc_roster.gd` can validate `NPCS.has(k)` and required fields (`id`, `display_name`, `height_m`, `colors`, ...) the same way. |
| Gameplay data (skills, relationships, schedules) | Not read by `npc_builder.gd`; stored in the same dictionary for single-source-of-truth. Systems other than the visual builder consume these fields. |

## 6. Information missing from the current NPC design `[PROPOSED]`

- No `npc_roster.gd` exists at all (only `.uid`).
- No defined NPC IDs, names, roles, or values.
- No defined `colors` palettes (RGB/hex) for any NPC.
- No defined `height_m` per NPC.
- No defined `schedule` blocks per NPC.
- No defined skill/attribute values, relationship values, or thresholds.
- No defined `recruitment_requirements`, `side_objectives`, `decline_reasons`, or `leave_conditions`.
- No defined `relationship_progression` tiers.
- No mapping of which NPCs are `persistent` vs `ambient`.
- No defined `multiplayer_behavior` per NPC.
- No owner-approved `game_potential` / `mouthpiece_potential` values.

All of the above are proposed in Section 7 and require owner approval.

## 7. Proposed NPC roster entries `[PROPOSED - all values pending approval]`

Ten NPCs are proposed, one per directory entry in `PIMP_001_NPC_DIRECTORY.md`. They are deliberately distinct individuals, not interchangeable mission dispensers. All values are illustrative drafts.

### 7.1 `madam_rosalie_01` — Rosalie DuVall

- **Name:** Rosalie DuVall
- **Location/District:** Old Oakland — `loc_club_velvet_rail` (primary)
- **Secondary location:** `loc_venue_grand_orpheum` (booking nights)
- **Role:** Club owner / manager (`club_owner_manager`)
- **Personality/Behavior:** Shrewd, protective of her house, evaluates players before dealing. Warms up only after demonstrated discretion.
- **Skills:** game 40, mouthpiece 70, discretion 85, charisma 75, reliability 60, nerve 50
- **Attributes:** high discretion, high charisma, moderate reliability
- **Game/Mouthpiece potential:** game 40, mouthpiece 70
- **Starting relationship:** 10
- **Trust/Loyalty/Morale/Reputation:** trust 30, loyalty 50, morale 70, reputation 65
- **Schedule:** Mon–Sat afternoon..evening at club; Sunday off-duty
- **Availability:** `appointment`
- **Dialogue:** measured, business-leaning, indirect
- **Conversation opportunities:** club access, recruitment referrals, crew management, venue bookings, discretion favors
- **Recruitment eligibility:** Conditional (only if player proves trust; otherwise manages but does not join)
- **Recruitment requirements:** trust ≥ 50, relationship ≥ 40, reputation ≥ 15, mouthpiece ≥ 40
- **Side objectives:** `obj_madam_access`, `obj_venue_booking`, `obj_crew_earnings`
- **Relationship progression:** +25 → booking referrals; +50 → conditional recruitment conversation; +75 → priority access
- **Decline reasons:** insufficient trust, player too reckless, house already committed
- **Ask for time:** needs to consult her staff before committing
- **Leave conditions:** N/A (not a crew member unless conditionally recruited)
- **Persistence/multiplayer:** `persistent`, `server_owned_shared`
- **Visual build:** standard (blazer/fur); `colors` TBD

### 7.2 `bartender_sam_01` — Sam "Two-Bottle" Callahan

- **Name:** Sam Callahan
- **Location/District:** West Oakland — `loc_bar_the_rusty_nail` (primary)
- **Secondary location:** `loc_gathering_the_stoop` (evenings)
- **Role:** Bartender / informant (`bartender`)
- **Personality/Behavior:** Loquacious, trades information for drinks and favors, knows everyone's business, neutral but observant.
- **Skills:** game 30, mouthpiece 60, discretion 50, charisma 65, reliability 45, nerve 55
- **Game/Mouthpiece potential:** game 30, mouthpiece 60
- **Starting relationship:** 0
- **Trust/Loyalty/Morale/Reputation:** trust 20, loyalty 40, morale 60, reputation 45
- **Schedule:** daily morning..late_night at the bar
- **Availability:** `always` (during operating hours)
- **Dialogue:** chatty, rumor-mongering, friendly but guarded on sources
- **Conversation opportunities:** street intelligence, rival movements, local gossip, drink favors
- **Recruitment eligibility:** No (not recruitable; remains independent informant)
- **Side objectives:** `obj_informant_tip`, `obj_rival_watch`
- **Relationship progression:** +20 → better tips; +40 → exclusive information
- **Decline reasons:** N/A (not recruited)
- **Leave conditions:** N/A
- **Persistence/multiplayer:** `persistent`, `server_owned_shared`
- **Visual build:** standard; `colors` TBD

### 7.3 `performer_lola_01` — Lola Monroe

- **Name:** Lola Monroe
- **Location/District:** Uptown — `loc_venue_grand_orpheum` (primary)
- **Secondary location:** `loc_club_velvet_rail` (guest nights)
- **Role:** Club performer (`potential_recruit`)
- **Personality/Behavior:** Ambitious, proud of her act, wants a bigger stage, skeptical of promises, responds to respect and clear terms.
- **Skills:** game 55, mouthpiece 45, discretion 40, charisma 80, reliability 55, nerve 65
- **Game/Mouthpiece potential:** game 55, mouthpiece 45
- **Starting relationship:** 5
- **Trust/Loyalty/Morale/Reputation:** trust 25, loyalty 30, morale 65, reputation 55
- **Schedule:** Thu–Sat early_evening..late_night on stage; other days off-duty
- **Availability:** `scheduled`
- **Dialogue:** warm but direct, performance-focused, ambitious
- **Conversation opportunities:** her act, booking negotiations, recruitment, crew performer role
- **Recruitment eligibility:** Yes
- **Recruitment requirements:** relationship ≥ 25, reputation ≥ 10, game ≥ 20 or mouthpiece ≥ 30, present at venue (evening)
- **Side objectives:** `obj_recruit_lola`
- **Relationship progression:** +25 → recruitment conversation unlocked; +50 → priority booking; +75 → crew lead performer
- **Decline reasons:** terms not respectful, player reputation too low, better offer elsewhere
- **Ask for time:** wants to think over the offer after her set
- **Leave conditions:** morale ≤ 20, relationship ≤ -40, rival poaching with better terms
- **Persistence/multiplayer:** `persistent`, `server_owned_shared`
- **Visual build:** `boss_female_01`-style (dress); `colors["dress"]` TBD

### 7.4 `informant_miles_01` — Miles Crowe

- **Name:** Miles Crowe
- **Location/District:** West Oakland — `loc_gathering_the_stoop` (primary)
- **Secondary location:** `loc_bar_the_rusty_nail` (evenings)
- **Role:** Street informant (`informant`)
- **Personality/Behavior:** Cautious, street-smart, sells information not loyalty, disappears when heat rises.
- **Skills:** game 35, mouthpiece 50, discretion 75, charisma 50, reliability 40, nerve 60
- **Game/Mouthpiece potential:** game 35, mouthpiece 50
- **Starting relationship:** -5
- **Trust/Loyalty/Morale/Reputation:** trust 10, loyalty 20, morale 55, reputation 30
- **Schedule:** day..evening at the stoop; late_night off-duty
- **Availability:** `rare`
- **Dialogue:** guarded, transactional, speaks in hints
- **Conversation opportunities:** street intelligence, heat levels, safe meeting spots, tip trades
- **Recruitment eligibility:** No
- **Side objectives:** `obj_informant_tip`
- **Relationship progression:** +15 → regular tips; +30 → exclusive intel
- **Decline reasons:** N/A
- **Leave conditions:** N/A
- **Persistence/multiplayer:** `persistent`, `server_owned_shared`
- **Visual build:** standard; `colors` TBD

### 7.5 `business_contact_dora_01` — Dora Vance

- **Name:** Dora Vance
- **Location/District:** Temescal — `loc_storefront_vance_goods` (primary)
- **Secondary location:** `loc_office_vance_holdings` (afternoons)
- **Role:** Business owner / supplier (`business_contact`)
- **Personality/Behavior:** Pragmatic, profit-driven, respects punctuality and clear contracts, dislikes drama in her shop.
- **Skills:** game 45, mouthpiece 55, discretion 60, charisma 60, reliability 75, nerve 50
- **Game/Mouthpiece potential:** game 45, mouthpiece 55
- **Starting relationship:** 0
- **Trust/Loyalty/Morale/Reputation:** trust 25, loyalty 50, morale 70, reputation 50
- **Schedule:** Mon–Fri morning..afternoon; weekends off-duty
- **Availability:** `appointment`
- **Dialogue:** direct, businesslike, contract-focused
- **Conversation opportunities:** supply terms, business development, crew operations, legitimate cover
- **Recruitment eligibility:** No
- **Side objectives:** `obj_business_supply`
- **Relationship progression:** +25 → better terms; +50 → priority supply
- **Decline reasons:** N/A
- **Leave conditions:** N/A
- **Persistence/multiplayer:** `persistent`, `server_owned_shared`
- **Visual build:** standard; `colors` TBD

### 7.6 `restaurant_owner_tony_01` — Tony Rinaldi

- **Name:** Tony Rinaldi
- **Location/District:** Jack London Square — `loc_restaurant_fiori` (primary)
- **Secondary location:** none
- **Role:** Restaurant owner (`business_contact`)
- **Personality/Behavior:** Hospitable, proud of his kitchen, values regulars, turns away trouble, discreet about back-room meetings.
- **Skills:** game 40, mouthpiece 50, discretion 65, charisma 70, reliability 70, nerve 45
- **Game/Mouthpiece potential:** game 40, mouthpiece 50
- **Starting relationship:** 0
- **Trust/Loyalty/Morale/Reputation:** trust 30, loyalty 60, morale 75, reputation 55
- **Schedule:** daily midday..late_night; closed overnight
- **Availability:** `always` (during operating hours)
- **Dialogue:** welcoming, hospitable, quietly observant
- **Conversation opportunities:** client dinners, private meetings, neighborhood news, favors
- **Recruitment eligibility:** No
- **Side objectives:** `obj_client_dinner`
- **Relationship progression:** +20 → regular table; +40 → private room access
- **Decline reasons:** N/A
- **Leave conditions:** N/A
- **Persistence/multiplayer:** `persistent`, `server_owned_shared`
- **Visual build:** standard; `colors` TBD

### 7.7 `rival_pimp_deacon_01` — Deacon

- **Name:** Deacon
- **Location/District:** Uptown — `loc_hotel_marlowe` (primary, rotating)
- **Secondary location:** `loc_venue_grand_orpheum` (occasionally)
- **Role:** Competing operator (`rival`)
- **Personality/Behavior:** Confident, territorial, polite to your face while working your crew, probes for weakness.
- **Skills:** game 65, mouthpiece 75, discretion 55, charisma 80, reliability 40, nerve 80
- **Game/Mouthpiece potential:** game 65, mouthpiece 75
- **Starting relationship:** -25
- **Trust/Loyalty/Morale/Reputation:** trust 0, loyalty 0, morale 80, reputation 70
- **Schedule:** rotating; evenings at the hotel or venue
- **Availability:** `rare`
- **Dialogue:** smooth, competitive, probing
- **Conversation opportunities:** rivalry, crew poaching attempts, territory, threats (non-explicit, non-coercive posturing)
- **Recruitment eligibility:** No (antagonist, never a recruit)
- **Side objectives:** `obj_rival_watch`
- **Relationship progression:** negative only; relationship can worsen through conflict
- **Decline reasons:** N/A
- **Leave conditions:** N/A
- **Persistence/multiplayer:** `persistent`, `server_owned_shared`
- **Visual build:** standard; `colors` TBD

### 7.8 `client_eleanor_01` — Eleanor Whitmore

- **Name:** Eleanor Whitmore
- **Location/District:** Piedmont — `loc_private_whisper_room` (primary)
- **Secondary location:** `loc_restaurant_fiori` (dinner)
- **Role:** Recurring client (`recurring_client`)
- **Personality/Behavior:** Discreet, wealthy, values privacy and punctuality, pays well for reliability, hard to earn trust.
- **Skills:** game 50, mouthpiece 60, discretion 90, charisma 65, reliability 80, nerve 35
- **Game/Mouthpiece potential:** game 50, mouthpiece 60
- **Starting relationship:** 10
- **Trust/Loyalty/Morale/Reputation:** trust 20, loyalty 40, morale 70, reputation 60
- **Schedule:** by appointment; evenings
- **Availability:** `appointment`
- **Dialogue:** reserved, precise, discreet
- **Conversation opportunities:** private meetings, client needs, discretion, feedback
- **Recruitment eligibility:** No (clients are not crew)
- **Side objectives:** `obj_client_dinner`, `obj_private_meet`
- **Relationship progression:** +25 → standing appointment; +50 → private trust
- **Decline reasons:** N/A
- **Leave conditions:** N/A
- **Persistence/multiplayer:** `persistent`, `server_owned_shared`
- **Visual build:** standard; `colors` TBD

### 7.9 `apartment_landlord_01` — Harold Greer

- **Name:** Harold Greer
- **Location/District:** West Oakland — `loc_apartment_block_oak` (primary)
- **Secondary location:** none
- **Role:** Landlord / property manager (`business_contact`)
- **Personality/Behavior:** Gruff, rent-focused, tolerant of quiet tenants, quick to evict trouble, not easily impressed.
- **Skills:** game 35, mouthpiece 40, discretion 45, charisma 40, reliability 65, nerve 50
- **Game/Mouthpiece potential:** game 35, mouthpiece 40
- **Starting relationship:** -10
- **Trust/Loyalty/Morale/Reputation:** trust 15, loyalty 30, morale 55, reputation 35
- **Schedule:** Mon–Sat morning..afternoon; evenings off-duty
- **Availability:** `appointment`
- **Dialogue:** blunt, impatient, property-focused
- **Conversation opportunities:** apartment access, tenant issues, rent, quiet arrangements
- **Recruitment eligibility:** No
- **Side objectives:** none (environmental contact)
- **Relationship progression:** +15 → lenient on noise; +30 → after-hours access
- **Decline reasons:** N/A
- **Leave conditions:** N/A
- **Persistence/multiplayer:** `persistent`, `server_owned_shared`
- **Visual build:** standard; `colors` TBD

### 7.10 `recruit_jessie_01` — Jessie

- **Name:** Jessie
- **Location/District:** Old Oakland — `loc_club_velvet_rail` (primary)
- **Secondary location:** `loc_gathering_the_stoop` (daytime)
- **Role:** Potential recruit (`potential_recruit`)
- **Personality/Behavior:** Cautious, new to the city, wants steady work and protection, loyal once trust is earned, easily spooked by heavy-handedness.
- **Skills:** game 25, mouthpiece 35, discretion 50, charisma 55, reliability 50, nerve 30
- **Game/Mouthpiece potential:** game 25, mouthpiece 35
- **Starting relationship:** 0
- **Trust/Loyalty/Morale/Reputation:** trust 15, loyalty 35, morale 60, reputation 20
- **Schedule:** day..early_evening at the club or stoop; late_night off-duty
- **Availability:** `scheduled`
- **Dialogue:** earnest, nervous, hopeful, direct
- **Conversation opportunities:** steady work, safety, crew role, what the player offers
- **Recruitment eligibility:** Yes
- **Recruitment requirements:** relationship ≥ 15, reputation ≥ 5, game ≥ 15 or mouthpiece ≥ 20, not pressured
- **Side objectives:** `obj_recruit_jessie`
- **Relationship progression:** +25 → recruitment conversation; +50 → crew earner; +75 → trusted associate
- **Decline reasons:** player too aggressive, insufficient protection offered, needs more time
- **Ask for time:** wants to sleep on it and talk to someone she trusts first
- **Leave conditions:** morale ≤ 20, relationship ≤ -40, feeling unsafe or disrespected
- **Persistence/multiplayer:** `persistent`, `server_owned_shared`
- **Visual build:** standard; `colors` TBD

## 8. Recruitment system summary `[PROPOSED]`

- Pimp players may approach eligible adult NPCs (`potential_recruit`, conditionally `club_owner_manager`).
- Recruitment depends on Game, Mouthpiece, reputation, relationship, and circumstances — never automatic.
- NPCs may `accept`, `decline`, or `ask_for_time`.
- Recruited NPCs voluntarily join the crew and can become earners.
- Each recruited NPC tracks individual loyalty, morale, preferences, skills, and progression.
- NPCs can leave if relationships deteriorate (see `PIMP_001_NPC_SCHEDULES_AND_RELATIONSHIPS.md`).
- All interactions adult, voluntary, consensual, non-explicit. No trafficking, coercion, forced recruitment, underage characters.

## 9. Assumptions requiring owner approval `[PROPOSED]`

All roster entries and schema values in this document are proposed. Specifically requiring approval:

1. Creation of `data/npcs/npc_roster.gd` and its exact schema/fields.
2. Every NPC name, ID, role, district, location, skill, attribute, relationship, trust, loyalty, morale, reputation value.
3. Every `colors` palette and `height_m`.
4. Every schedule block and availability class.
5. Every recruitment threshold and outcome rule.
6. Every side objective, decline reason, and leave condition.
7. Every `relationship_progression` tier.
8. The persistent/ambient and multiplayer_behavior classification per NPC.
9. Whether gameplay data (skills, relationships) lives in the same `NPCS` dictionary `npc_builder.gd` reads, or in a separate structure.

## 10. What is NOT approved

- No NPC value in this document is approved.
- No runtime code is implemented.
- `npc_builder.gd` is not modified.
- The dependency `npc_builder.gd` → `NpcRoster.NPCS` remains broken until `npc_roster.gd` is created post-approval.

## 11. Open questions for owner

- Should `NpcRoster.NPCS` hold only visual fields (for `npc_builder.gd`) with gameplay data in a separate registry, or one combined dictionary as proposed?
- Is conditional recruitment of `madam_rosalie_01` acceptable, or should she never be a crew member?
- Should `rival_pimp_deacon_01` ever be recruitable under any circumstance? (Proposed: never.)
- Are the `boss_female_01`/`standard` visual branch color requirements sufficient, or should each NPC declare its build variant explicitly?
