# PIMP-001 LOCATION DIRECTORY

**Status:** Proposed design documentation (pending owner approval)
**Career scope:** Pimp (career 1 of 8)
**Branch/commit:** `kilo/location-001` @ `e348dcb`

## 1. Purpose

Defines the Pimp location directory for LOCATION-001 (Oakland). Every location receives a stable ID, city, district, type, purpose, associated NPCs, available interactions, objectives, interior flag, access rules, time-of-day availability, reputation requirement, and connections to other locations. This directory is the single source of truth referenced by `SHARED_LOCATION_AND_NPC_REGISTRY.md` and `PIMP_001_OBJECTIVE_CATALOG.md`.

## 2. Established context (from repository state)

- LOCATION-001 covers Oakland; Chicago is a future scope.
- Two shards (`shard_01`, `shard_02`), 100 players/shard target (README).
- Server-authoritative; locations persist on the server; clients replicate relevant state.
- Interiors are instanced; see `PIMP_001_INTERIOR_REQUIREMENTS.md`.
- No changes to Hydro geography or road layouts.

## 3. Location data schema (proposed)

Each directory entry is a Dictionary with these fields:

| Field | Type | Description |
|---|---|---|
| `id` | String | Stable snake_case location key (e.g. `loc_club_velvet_rail`) |
| `display_name` | String | Human-readable name |
| `city` | String | `oakland` |
| `district` | String | District key (see Section 4) |
| `type` | String | `club` / `venue` / `hotel_motel` / `bar_lounge` / `restaurant` / `apartment` / `storefront` / `gathering_spot` / `business_office` / `private_meeting` |
| `purpose` | String | Short description of what the location is for in the Pimp career |
| `interior` | bool | `true` if an instanced interior scene |
| `capacity` | int | Max concurrent players/NPCs inside |
| `access` | String | `public` / `member` / `reputation_gated` / `private` / `appointment` |
| `rep_requirement` | int | Minimum player reputation to enter (0 = none) |
| `time_of_day` | Array[String] | Times the location is active (e.g. `["evening","night"]`) |
| `weekdays` | Array[int] | Days of week active (0=Mon..6=Sun), empty = all |
| `npcs` | Array[String] | NPC IDs primarily/secondarily assigned here |
| `interactions` | Array[String] | Interaction IDs available (recruit, negotiate, gather_info, manage, etc.) |
| `objectives` | Array[String] | Objective IDs originating here |
| `connections` | Array[String] | Connected location IDs (travel/adjacency) |

## 4. Districts (proposed)

| District ID | Display name | Character |
|---|---|---|
| `dist_old_oakland` | Old Oakland | Historic waterfront district; clubs, warehouses, street gathering spots |
| `dist_uptown` | Uptown | Upscale venues, hotels, restaurants, business offices |
| `dist_jack_london` | Jack London Square | Waterfront dining, bars, gathering spots, tourist traffic |
| `dist_west_oakland` | West Oakland | Neighborhood clubs, storefronts, apartments, street life |
| `dist_lake_merritt` | Lake Merritt | Parks, cafes, private meeting spots, residential |
| `dist_temescal` | Temescal | Storefronts, small businesses, mixed-use |
| `dist_broadway` | Broadway | Theaters, nightlife, upscale clubs |
| `dist_piedmont` | Piedmont | Quiet residential, private estates, discreet meeting places |

## 5. Proposed location directory

| Location ID | Display name | District | Type | Access | Time | Rep req | Primary NPCs |
|---|---|---|---|---|---|---|---|
| `loc_club_velvet_rail` | The Velvet Rail | `dist_old_oakland` | club | public | evening, night | 0 | madam_rosalie_01, performer_lola_01, bartender_sam_01 |
| `loc_venue_grand_orpheum` | Grand Orpheum | `dist_uptown` | upscale_venue | reputation_gated | evening, night | 25 | performer_lola_01, client_eleanor_01 |
| `loc_hotel_marlowe` | Marlowe Hotel | `dist_uptown` | hotel_motel | public | all | 0 | rival_pimp_deacon_01 (rotating), client_eleanor_01 |
| `loc_bar_the_rusty_nail` | The Rusty Nail | `dist_west_oakland` | bar_lounge | public | evening, night | 0 | bartender_sam_01, informant_miles_01 |
| `loc_restaurant_fiori` | Fiori | `dist_jack_london` | restaurant | public | lunch, dinner | 0 | restaurant_owner_tony_01 |
| `loc_apartment_block_oak` | Oak Street Apartments | `dist_west_oakland` | apartment | private | all | 0 | apartment_landlord_01 |
| `loc_storefront_vance_goods` | Vance Goods | `dist_temescal` | storefront | public | day | 0 | business_contact_dora_01 |
| `loc_gathering_the_stoop` | The Stoop | `dist_west_oakland` | gathering_spot | public | day, evening | 0 | informant_miles_01 |
| `loc_office_vance_holdings` | Vance Holdings | `dist_uptown` | business_office | appointment | day | 10 | business_contact_dora_01 |
| `loc_private_whisper_room` | Whisper Room | `dist_piedmont` | private_meeting | private | evening, night | 15 | client_eleanor_01 |

## 6. Interactions per location (proposed)

| Location | Interactions |
|---|---|
| `loc_club_velvet_rail` | recruit, negotiate, gather_info, manage_earner, social |
| `loc_venue_grand_orpheum` | recruit, negotiate, social, client_meet |
| `loc_hotel_marlowe` | negotiate, client_meet, gather_info, private_meet |
| `loc_bar_the_rusty_nail` | recruit, gather_info, social, negotiate |
| `loc_restaurant_fiori` | client_meet, social, negotiate |
| `loc_apartment_block_oak` | manage_earner, private_meet |
| `loc_storefront_vance_goods` | business_dev, gather_info, social |
| `loc_gathering_the_stoop` | recruit, gather_info, social |
| `loc_office_vance_holdings` | business_dev, negotiate, manage |
| `loc_private_whisper_room` | client_meet, negotiate, private_meet |

## 7. Connections (proposed)

- `dist_old_oakland` <-> `dist_west_oakland` (adjacent)
- `dist_uptown` <-> `dist_jack_london` (adjacent)
- `dist_west_oakland` <-> `dist_temescal` (adjacent)
- `dist_lake_merritt` <-> `dist_uptown` (adjacent)
- `dist_piedmont` connected by appointment only (no street adjacency)

## 8. Multiplayer notes (summary; full detail in `LOCATION_001_MULTIPLAYER_AND_PERFORMANCE.md`)

- Public locations are shared instances; all players in the same district see the same NPCs.
- Private/interior locations are instanced per party or per player group with capacity limits.
- NPCs at a location are server-owned; players cannot spawn duplicate copies.

## 9. Assumptions requiring owner approval

- All district names, location names, IDs, capacities, access rules, reputation requirements, and time-of-day values are proposed and not yet approved.
- Whether `loc_private_whisper_room` requires reputation 15 is unapproved.
- The exact district adjacency/travel model is unapproved.
