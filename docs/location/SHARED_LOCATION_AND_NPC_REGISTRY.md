# SHARED LOCATION AND NPC REGISTRY

**Status:** Proposed design documentation (pending owner approval)
**Career scope:** All 8 careers (Pimp is career 1)
**Branch/commit:** `kilo/location-001` @ `e348dcb`

## 1. Purpose

Defines the master registry that prevents duplicate locations and NPCs across careers. Locations are career-agnostic venues; NPCs are shared where appropriate. The registry is updated as each career is developed. This ensures a club, hotel, restaurant, apartment, or gathering place exists once and serves multiple careers, rather than being re-created per career.

## 2. Established context

- Eight careers total; Pimp is career 1 and the only one in scope for LOCATION-001.
- The same venue supports different interactions depending on the player's career, skills, reputation, and relationships (`SHARED_OBJECTIVE_FRAMEWORK.md`).
- No production gameplay code; documentation only.

## 3. Registry design (proposed)

The registry is a server-owned data structure with two top-level maps:

- `LOCATIONS: Dictionary` — keyed by location ID → location entry (see `PIMP_001_LOCATION_DIRECTORY.md` schema).
- `NPCS: Dictionary` — keyed by NPC ID → NPC entry (see `PIMP_001_NPC_DIRECTORY.md` schema and `PIMP_001_NPC_ROSTER_PROPOSAL.md`).

Each entry records the careers that use it, preventing duplicate creation.

### Location entry career usage (proposed addition)

| Field | Type | Description |
|---|---|---|
| `careers` | Array[String] | Careers that use this location (e.g. `["pimp"]`) |
| `interactions_by_career` | Dictionary | Career → list of interaction IDs available at this location |

### NPC entry career usage (proposed addition)

| Field | Type | Description |
|---|---|---|
| `careers` | Array[String] | Careers that can interact with this NPC |
| `recruitable_by` | Array[String] | Careers that may recruit this NPC |

## 4. Registration rules (proposed)

1. **Create once.** A location or NPC is registered the first time any career references it.
2. **Reuse across careers.** Later careers add their interactions to the existing entry rather than creating a duplicate location/NPC.
3. **Career-scoped interactions.** Each career sees only its own interactions at a shared location, filtered by career, skills, reputation, and relationships.
4. **Single NPC instance.** Each NPC ID exists once per shard. Relationship state is per player-NPC pair.
5. **No orphan entries.** A location or NPC may be retired but not duplicated under a new ID for the same concept.

## 5. Pimp registry seed (proposed)

Based on `PIMP_001_LOCATION_DIRECTORY.md` and `PIMP_001_NPC_DIRECTORY.md`:

**Locations (10):** `loc_club_velvet_rail`, `loc_venue_grand_orpheum`, `loc_hotel_marlowe`, `loc_bar_the_rusty_nail`, `loc_restaurant_fiori`, `loc_apartment_block_oak`, `loc_storefront_vance_goods`, `loc_gathering_the_stoop`, `loc_office_vance_holdings`, `loc_private_whisper_room`.

**NPCs (10):** `madam_rosalie_01`, `bartender_sam_01`, `performer_lola_01`, `informant_miles_01`, `business_contact_dora_01`, `restaurant_owner_tony_01`, `rival_pimp_deacon_01`, `client_eleanor_01`, `apartment_landlord_01`, `recruit_jessie_01`.

All are registered with `careers: ["pimp"]` at Pimp launch. Future careers append their career ID.

## 6. Multiplayer and replication (summary)

- The registry is server-owned; one canonical instance per location/NPC per shard.
- Clients never spawn their own copy of a world NPC or location.
- NPC replication: persistent NPCs replicated when a player is in the same location/interior; ambient NPCs not individually replicated.
- Relationship state is per player-NPC pair and stored server-side.

## 7. Update process (proposed)

When a new career is developed:
1. Review `LOCATIONS` and `NPCS` for reusable entries.
2. Add new location/NPC IDs only when no existing entry fits.
3. Append the new career to `careers` / `interactions_by_career` / `recruitable_by` on reused entries.
4. Update `SHARED_LOCATION_AND_NPC_REGISTRY.md` documentation.

## 8. Assumptions requiring owner approval

- The registry data structure (Dictionary shape) and `careers`/`interactions_by_career` fields are unapproved.
- Whether the registry lives in server memory, a script resource, or a data file is unapproved.
- The retirement/deprecation process for entries is unapproved.
