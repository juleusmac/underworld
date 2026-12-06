# PIMP-001 NPC DIRECTORY

**Status:** Proposed design documentation (pending owner approval)
**Career scope:** Pimp (career 1 of 8)
**Branch/commit:** `kilo/location-001` @ `e348dcb`

## 1. Purpose

Defines the Pimp NPC directory for LOCATION-001. Every NPC receives a stable ID, name, role (career or civilian), primary and secondary location, district, personality, mood, skills, attributes, dialogue personality, conversation opportunities, interactions, opportunities, consequences, and persistence class (persistent vs ambient). This directory is referenced by `PIMP_001_NPC_SCHEDULES_AND_RELATIONSHIPS.md`, `PIMP_001_OBJECTIVE_CATALOG.md`, and `PIMP_001_NPC_ROSTER_PROPOSAL.md`.

## 2. Established context

- `data/npcs/npc_builder.gd` reads `NpcRoster.NPCS[npc_key]` and requires at minimum `display_name` (String), `height_m` (float), and `colors` (Dictionary). Visual colors differ between the `boss_female_01` build (`dress`) and the standard build (`blazer`, `blazer_embroidery`, `fur_collar`, `shirt`, `trousers`, `beard`).
- `data/npcs/npc_roster.gd` does not exist; this assignment proposes its schema (see `PIMP_001_NPC_ROSTER_PROPOSAL.md`) but does not implement runtime code.
- All NPCs are adults. All interactions are voluntary, consensual, and non-explicit. No trafficking, coercion, forced recruitment, or underage characters.

## 3. NPC categories (proposed)

| Category | Description | Recruitable | Persistent |
|---|---|---|---|
| `potential_recruit` | Adult civilian eligible to join the player's crew | Yes | Yes (once recruited) |
| `crew` | Already recruited, serving as an earner or associate | N/A | Yes |
| `independent_worker` | Adult independent worker not seeking a crew | No | Yes |
| `recurring_client` | Client who buys services/goods | No | Yes |
| `club_owner_manager` | Venue operator who controls access and bookings | Conditional | Yes |
| `bartender` | Bar staff, often an informant | No | Yes |
| `business_contact` | Legitimate business owner / supplier | No | Yes |
| `informant` | Street-level information source | No | Ambient/persistent |
| `rival` | Competing operator; antagonist, not a recruit | No | Yes |
| `ambient` | Background NPC, not a meaningful interaction target | No | Ambient |

## 4. NPC data schema (proposed)

| Field | Type | Description |
|---|---|---|
| `id` | String | Stable snake_case NPC key |
| `display_name` | String | Required by `npc_builder.gd` |
| `category` | String | One of the categories above |
| `role` | String | Career or civilian role (e.g. club manager, bartender, performer) |
| `district` | String | District key |
| `primary_location` | String | Location ID where the NPC is usually found |
| `secondary_location` | String or null | Alternate location |
| `height_m` | float | Required by `npc_builder.gd` |
| `colors` | Dictionary | Required by `npc_builder.gd` (skin, hair, jewelry_metal, plus clothing) |
| `personality` | String | Archetype (e.g. cautious, ambitious, loyal, guarded) |
| `behavior` | String | Short behavioral description |
| `skills` | Dictionary | e.g. `{ "game": 0..100, "mouthpiece": 0..100, ... }` |
| `attributes` | Dictionary | e.g. discretion, charisma, reliability, nerve |
| `game_potential` | int | Recruitment/relevant skill ceiling (0..100) |
| `mouthpiece_potential` | int | Recruitment/relevant skill ceiling (0..100) |
| `starting_relationship` | int | Initial player relationship (-100..100) |
| `trust` | int | Trust level (0..100) |
| `loyalty` | int | Loyalty to player/crew (0..100) |
| `morale` | int | Current morale (0..100) |
| `reputation` | int | Community reputation (0..100) |
| `schedule` | Dictionary | Time-of-day/weekday schedule |
| `availability` | String | `always` / `scheduled` / `appointment` / `rare` |
| `dialogue_personality` | String | Conversation tone |
| `conversation_opportunities` | Array[String] | Conversation topic IDs |
| `recruitment_eligibility` | Dictionary | Requirements to attempt recruitment |
| `recruitment_requirements` | Dictionary | Detailed requirements (skill, rep, relationship, circumstances) |
| `side_objectives` | Array[String] | Side objective IDs involving this NPC |
| `relationship_progression` | Dictionary | Relationship tiers and unlocks |
| `decline_reasons` | Array[String] | Why the NPC might decline recruitment |
| `leave_conditions` | Array[String] | Conditions under which the NPC leaves the crew |
| `persistence` | String | `persistent` or `ambient` |
| `multiplayer_behavior` | String | `server_owned_shared` or `player_specific` |

## 5. Proposed NPC directory (summary; full entries in `PIMP_001_NPC_ROSTER_PROPOSAL.md`)

| NPC ID | Name | Category | Role | District | Primary location | Recruitable | Persistence |
|---|---|---|---|---|---|---|---|
| `madam_rosalie_01` | Rosalie DuVall | club_owner_manager | Club manager | `dist_old_oakland` | `loc_club_velvet_rail` | Conditional | persistent |
| `bartender_sam_01` | Sam Callahan | bartender | Bartender / informant | `dist_west_oakland` | `loc_bar_the_rusty_nail` | No | persistent |
| `performer_lola_01` | Lola Monroe | potential_recruit | Club performer | `dist_uptown` | `loc_venue_grand_orpheum` | Yes | persistent |
| `informant_miles_01` | Miles Crowe | informant | Street informant | `dist_west_oakland` | `loc_gathering_the_stoop` | No | persistent |
| `business_contact_dora_01` | Dora Vance | business_contact | Business owner | `dist_temescal` | `loc_storefront_vance_goods` | No | persistent |
| `restaurant_owner_tony_01` | Tony Rinaldi | business_contact | Restaurant owner | `dist_jack_london` | `loc_restaurant_fiori` | No | persistent |
| `rival_pimp_deacon_01` | Deacon | rival | Competing operator | `dist_uptown` | `loc_hotel_marlowe` | No | persistent |
| `client_eleanor_01` | Eleanor Whitmore | recurring_client | Client | `dist_piedmont` | `loc_private_whisper_room` | No | persistent |
| `apartment_landlord_01` | Harold Greer | business_contact | Landlord | `dist_west_oakland` | `loc_apartment_block_oak` | No | persistent |
| `recruit_jessie_01` | Jessie | potential_recruit | Various | `dist_old_oakland` | `loc_club_velvet_rail` | Yes | persistent |

## 6. Recruitment eligibility policy (proposed)

- Only `potential_recruit` and conditionally `club_owner_manager` NPCs are eligible for recruitment.
- Recruitment requires: sufficient Game and/or Mouthpiece (per NPC thresholds), sufficient reputation, sufficient relationship, correct schedule/availability, and voluntary NPC consent.
- Recruitment is a multi-interaction relationship-building process, not a single button press.
- NPCs may accept, decline, or ask for time.
- Recruited NPCs become crew and can serve as earners.

## 7. Assumptions requiring owner approval

- All NPC names, IDs, roles, skill values, relationship values, and thresholds are proposed and not yet approved.
- Whether `madam_rosalie_01` is conditionally recruitable is unapproved.
- The exact category set and persistence assignments are unapproved.
