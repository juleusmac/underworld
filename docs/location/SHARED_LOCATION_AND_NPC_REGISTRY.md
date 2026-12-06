# SHARED LOCATION AND NPC REGISTRY

**Status:** Proposed design documentation (pending owner approval)
**Career scope:** All 8 careers (Pimp is career 1)
**Branch/commit:** `kilo/location-001` @ `e348dcb` (baseline) / `6cc09de` (R3)
**Revision:** R3 — validated against Hydro geography, multi-career, no data duplication

## 1. Purpose

Defines the master registry that prevents duplicate locations and NPCs across careers. Locations are career-agnostic venues; NPCs are shared where appropriate. The registry is updated as each career is developed. Revision 3 validates all district and location assignments against the Hydro registry (`tools/oakland_geo_qa/registry.example.json`), which defines exactly three district IDs: `downtown`, `west_oakland`, `lake_merritt`, and enforces that authoritative data is not duplicated across records.

## 2. Established context

- Eight careers total; Pimp is career 1 and the only one in scope for LOCATION-001.
- The same venue supports different interactions depending on the player's career, skills, reputation, and relationships (`SHARED_OBJECTIVE_FRAMEWORK.md`).
- No production gameplay code; documentation only.
- No changes to Hydro geography or road layouts.

## 3. Registry design (proposed)

The registry is a server-owned data structure with two top-level maps:

- `LOCATIONS: Dictionary` — keyed by location ID → location entry.
- `NPCS: Dictionary` — keyed by NPC ID → NPC entry.

Each entry records the careers that use it, preventing duplicate creation.

### Location entry career usage (proposed addition)

| Field | Type | Description |
|---|---|---|
| `careers` | Array[String] | Careers that use this location |
| `interactions_by_career` | Dictionary | Career → list of interaction IDs available at this location |
| `district` | String | Hydro-validated district key |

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
6. **No duplication of authoritative data.** The `NPCS` registry entry holds static definition data (Layers 1+2). Live world state (`current_location`, `schedule_state`, `is_recruited`) and per-player relationship state live in separate runtime records (`PIMP_001_NPC_RELATIONSHIP_DATA_MODEL.md`), not duplicated in the registry.
7. **Hydro-validated districts.** Every location's `district` field must be a valid Hydro district ID (`downtown`, `west_oakland`, `lake_merritt` per the registry). Districts not in the registry require Hydro approval.

## 5. Pimp registry seed (proposed)

Based on `PIMP_001_LOCATION_DIRECTORY.md` and `PIMP_001_NPC_ROSTER_PROPOSAL.md`:

**Locations (10):** `loc_club_velvet_rail`, `loc_venue_grand_orpheum`, `loc_hotel_marlowe`, `loc_bar_the_rusty_nail`, `loc_restaurant_fiori`, `loc_apartment_block_oak`, `loc_storefront_vance_goods`, `loc_gathering_the_stoop`, `loc_office_vance_holdings`, `loc_private_whisper_room`.

**NPCs (10):** `madam_rosalie_01`, `bartender_sam_01`, `performer_lola_01`, `informant_miles_01`, `business_contact_dora_01`, `restaurant_owner_tony_01`, `rival_pimp_deacon_01`, `client_eleanor_01`, `apartment_landlord_01`, `recruit_jessie_01`.

All are registered with `careers: ["pimp"]` at Pimp launch. Future careers append their career ID.

## 6. District validation against Hydro (R3 correction)

| District ID | In Hydro registry? | Name mapping? | Status |
|---|---|---|---|
| `downtown` | Yes | "Downtown Oakland" | Valid |
| `west_oakland` | Yes | No | Valid ID; name requires Hydro approval |
| `lake_merritt` | Yes | No | Valid ID; name requires Hydro approval |
| `uptown` | No | No | Requires Hydro approval |
| `jack_london` | No | No | Requires Hydro approval |
| `temescal` | No | No | Requires Hydro approval |
| `broadway` | No | No | Requires Hydro approval |
| `piedmont` | No | No | Requires Hydro approval |
| `old_oakland` | No | No | Does not exist; use `downtown` |

All R3 NPC district assignments use `downtown`, `west_oakland`, or `lake_merritt` and are Hydro-valid.

## 7. Multiplayer and replication (summary)

- The registry is server-owned; one canonical instance per location/NPC per shard.
- Clients never spawn their own copy of a world NPC or location.
- NPC replication: persistent NPCs replicated when a player is in the same location/interior; ambient NPCs not individually replicated.
- Relationship state is per player-NPC pair and stored server-side (not in the registry).

## 8. Update process (proposed)

When a new career is developed:
1. Review `LOCATIONS` and `NPCS` for reusable entries.
2. Add new location/NPC IDs only when no existing entry fits.
3. Append the new career to `careers` / `interactions_by_career` / `recruitable_by` on reused entries.
4. Validate any new district against the Hydro registry.
5. Update `SHARED_LOCATION_AND_NPC_REGISTRY.md` documentation.

## 9. Assumptions requiring owner approval

- The registry data structure and `careers`/`interactions_by_career` fields are unapproved.
- Whether the registry lives in server memory, a script resource, or a data file is unapproved.
- District name mappings for `west_oakland` and `lake_merritt` require Hydro approval.
