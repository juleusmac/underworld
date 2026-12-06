# PIMP-001 NPC DIRECTORY

**Status:** Proposed design documentation (pending owner approval)
**Career scope:** Pimp (career 1 of 8)
**Branch/commit:** `kilo/location-001` @ `e348dcb`
**Revision:** R2 — three-layer architecture, Hydro-validated districts

## 1. Purpose

Defines the Pimp NPC directory for LOCATION-001 (Oakland). Revision 2 splits each NPC into three layers: Identity/Appearance, Definition/Gameplay, and Persistent State. The visual builder (`npc_builder.gd`) reads only Layer 1; gameplay systems read Layers 2 and 3. Persistent state is per player-NPC pair and is never owned by the visual builder.

District assignments are validated against the Hydro registry (`tools/oakland_geo_qa/registry.example.json`), which defines exactly three districts: `downtown`, `west_oakland`, `lake_merritt`. Assignments to districts not in the registry are flagged as requiring Hydro approval.

## 2. Established context

- `data/npcs/npc_builder.gd` reads `NpcRoster.NPCS[npc_key]` and requires `display_name` (String), `height_m` (float), and `colors` (Dictionary).
- `data/npcs/npc_roster.gd` does not exist; this assignment proposes its schema but does not implement runtime code.
- `npc_builder.gd` branches on `npc_key == "boss_female_01"` to choose the dress build vs standard build. This key-based branching is an established implementation detail. R2 introduces an explicit `visual_build_variant` field; the required `npc_builder.gd` implementation change (branch on `visual_build_variant` instead of key) is identified for Ziva but not made here.
- All NPCs are adults. All interactions are voluntary, consensual, and non-explicit. No trafficking, coercion, forced recruitment, or underage characters.

## 3. Three-layer NPC model

### Layer 1 — Identity and Appearance (visual builder fields)

| Field | Type | Used by npc_builder | Description |
|---|---|---|---|
| `id` | String | No | Stable snake_case key |
| `display_name` | String | Yes | `npc.name = data["display_name"].replace(" ", "_")` |
| `height_m` | float | Yes | Capsule height |
| `visual_build_variant` | String | No* | `"standard"` or `"dress"` — requires npc_builder change to use |
| `colors` | Dictionary | Yes | `skin`, `hair`, `jewelry_metal`, plus variant-specific keys |

\* `npc_builder.gd` currently does not read `visual_build_variant`; it branches on key. See `PIMP_001_NPC_ROSTER_PROPOSAL.md` Section 2 for the required Ziva change.

### Layer 2 — Definition and Gameplay (static, shared)

| Field | Type | Description |
|---|---|---|
| `category` | String | NPC category |
| `role` | String | Career or civilian role |
| `district` | String | Hydro-validated district key |
| `primary_location` | String | Location ID |
| `secondary_location` | String | Alternate location or null |
| `personality` | String | Archetype |
| `behavior` | String | Behavioral description |
| `skills` | Dictionary | NPC current ability (Game, Mouthpiece, Negotiation, Networking, Leadership, ...) 0..100 |
| `attributes` | Dictionary | NPC traits (Charisma, Reliability, Discretion, Nerve, ...) 0..100 |
| `potential` | Dictionary | NPC long-term growth ceiling 0..100 |
| `dialogue_personality` | String | Conversation tone |
| `conversation_opportunities` | Array[String] | Conversation topic IDs |
| `recruitment_eligibility` | Dictionary | Whether recruitment can be attempted |
| `recruitment_requirements` | Dictionary | Thresholds |
| `side_objectives` | Array[String] | Side objective IDs |
| `relationship_progression` | Dictionary | Relationship tiers and unlocks |
| `decline_reasons` | Array[String] | Decline reasons |
| `leave_conditions` | Array[String] | Crew departure conditions |
| `schedule` | Dictionary | Weekday → time block → location ID or null |
| `availability` | String | `always`, `scheduled`, `appointment`, `rare` |
| `persistence` | String | `persistent` or `ambient` |
| `multiplayer_behavior` | String | `server_owned_shared` or `player_specific` |

### Layer 3 — Persistent State (server-owned, per player-NPC pair)

Defined in `PIMP_001_NPC_RELATIONSHIP_DATA_MODEL.md`. Not part of `NpcRoster.NPCS`.

## 4. NPC categories (proposed)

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

## 5. Hydro district validation (R2 correction)

Per `tools/oakland_geo_qa/registry.example.json`, valid district IDs are `downtown`, `west_oakland`, `lake_merritt`. Only `downtown` has a name mapping.

| NPC ID | District (proposed) | Hydro-valid? | Disposition |
|---|---|---|---|
| `madam_rosalie_01` | `downtown` | Yes | `downtown` is in registry; named "Downtown Oakland" |
| `bartender_sam_01` | `west_oakland` | Yes | `west_oakland` is in registry (ID only) |
| `performer_lola_01` | `downtown` | Yes | `downtown` is in registry |
| `informant_miles_01` | `west_oakland` | Yes | `west_oakland` is in registry (ID only) |
| `business_contact_dora_01` | `west_oakland` | Yes | `west_oakland` is in registry (ID only) |
| `restaurant_owner_tony_01` | `lake_merritt` | Yes | `lake_merritt` is in registry (ID only) |
| `rival_pimp_deacon_01` | `downtown` | Yes | `downtown` is in registry |
| `client_eleanor_01` | `lake_merritt` | Yes | `lake_merritt` is in registry (ID only) |
| `apartment_landlord_01` | `west_oakland` | Yes | `west_oakland` is in registry (ID only) |
| `recruit_jessie_01` | `downtown` | Yes | `downtown` is in registry |

All ten NPC district assignments are now Hydro-valid. `lake_merritt` and `west_oakland` have no name mapping in the registry and require Hydro naming approval if display names are needed.

## 6. Proposed NPC directory (summary; full entries in `PIMP_001_NPC_ROSTER_PROPOSAL.md`)

| NPC ID | Name | Category | Role | District | Primary location | Recruitable | Build variant |
|---|---|---|---|---|---|---|---|
| `madam_rosalie_01` | Rosalie DuVall | club_owner_manager | Club manager | `downtown` | `loc_club_velvet_rail` | Conditional | standard |
| `bartender_sam_01` | Sam Callahan | bartender | Bartender / informant | `west_oakland` | `loc_bar_the_rusty_nail` | No | standard |
| `performer_lola_01` | Lola Monroe | potential_recruit | Club performer | `downtown` | `loc_venue_grand_orpheum` | Yes | dress |
| `informant_miles_01` | Miles Crowe | informant | Street informant | `west_oakland` | `loc_gathering_the_stoop` | No | standard |
| `business_contact_dora_01` | Dora Vance | business_contact | Business owner | `west_oakland` | `loc_storefront_vance_goods` | No | standard |
| `restaurant_owner_tony_01` | Tony Rinaldi | business_contact | Restaurant owner | `lake_merritt` | `loc_restaurant_fiori` | No | standard |
| `rival_pimp_deacon_01` | Deacon | rival | Competing operator | `downtown` | `loc_hotel_marlowe` | No | standard |
| `client_eleanor_01` | Eleanor Whitmore | recurring_client | Client | `lake_merritt` | `loc_private_whisper_room` | No | standard |
| `apartment_landlord_01` | Harold Greer | business_contact | Landlord | `west_oakland` | `loc_apartment_block_oak` | No | standard |
| `recruit_jessie_01` | Jessie | potential_recruit | Various | `downtown` | `loc_club_velvet_rail` | Yes | standard |

## 7. Recruitment eligibility policy (proposed)

- Only `potential_recruit` and conditionally `club_owner_manager` NPCs are eligible for recruitment.
- Recruitment requires: sufficient Game and/or Mouthpiece (per NPC thresholds), sufficient reputation, sufficient relationship, correct schedule/availability, and voluntary NPC consent.
- Recruitment is a multi-interaction relationship-building process, not a single button press.
- NPCs may accept, decline, or ask for time.
- Recruited NPCs become crew and can serve as earners.
- Recruitment ownership is per-player and server-enforced (see `PIMP_001_RECRUITMENT_OWNERSHIP_RULES.md`).

## 8. Assumptions requiring owner approval

- All NPC names, IDs, roles, skill values, relationship values, and thresholds are proposed and not yet approved.
- Whether `madam_rosalie_01` is conditionally recruitable is unapproved.
- The exact category set and persistence assignments are unapproved.
- District name mappings for `west_oakland` and `lake_merritt` require Hydro approval.
