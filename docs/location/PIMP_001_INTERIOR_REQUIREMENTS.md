# PIMP-001 INTERIOR REQUIREMENTS

**Status:** Proposed design documentation (pending owner approval)
**Career scope:** Pimp (career 1 of 8)
**Branch/commit:** `kilo/location-001` @ `e348dcb`

## 1. Purpose

Defines interior scene requirements for the four Pimp interiors in LOCATION-001: neighborhood club, upscale venue, hotel/motel, and business office. Covers entry/exit, access control, rooms, NPC placement, interactive objects, activities, objectives, schedules, security, persistence, and multiplayer behavior. Interiors are modular and reusable across careers.

## 2. Established context

- Godot 4.7.2, `gl_compatibility` renderer (README). No renderer or lighting changes in this assignment.
- No changes to Hydro geography or road layouts.
- Interiors are instanced (see `PIMP_001_LOCATION_DIRECTORY.md` `interior` flag).
- No production gameplay code; documentation only.

## 3. Interior design principles

- **Modular and reusable.** Room templates (entry, main room, office, private room, storage, stage/bar) are assembled per venue; the same template serves club, venue, hotel, and office with different dressing.
- **Performance-conscious.** Interiors load/unload on entry/exit. Simulated only while players are present. Capacity limits prevent overcrowding.
- **Career-agnostic venue.** The same interior supports different interactions depending on the player's career, skills, reputation, and relationships (see `SHARED_LOCATION_AND_NPC_REGISTRY.md`).
- **Server-authoritative.** Access, NPC placement, objective state, and replication are resolved on the server.

## 4. Required interiors

| Interior ID | Location | District | Capacity | Access |
|---|---|---|---|---|
| `int_club_velvet_rail` | The Velvet Rail | `dist_old_oakland` | 40 | public |
| `int_venue_grand_orpheum` | Grand Orpheum | `dist_uptown` | 60 | reputation_gated |
| `int_hotel_marlowe` | Marlowe Hotel | `dist_uptown` | 30 | public |
| `int_office_vance_holdings` | Vance Holdings | `dist_uptown` | 8 | appointment |

## 5. Common room templates (proposed)

Each interior is composed of reusable room templates:

| Template | Purpose | Typical interactive objects |
|---|---|---|
| `room_entry` | Entry/exit, coat check, greeter | door, host stand, sign-in log |
| `room_main` | Main floor / bar / lounge | bar, tables, seating, stage, jukebox |
| `room_office` | Manager / business office | desk, safe, filing cabinet, phone |
| `room_private` | Private meeting room | table, chairs, lock |
| `room_storage` | Storage / back room | shelves, crates, ledger |
| `room_stage` | Performance stage | stage, mic stand, spotlight |

## 6. Per-interior requirements

### 6.1 The Velvet Rail — neighborhood club (`int_club_velvet_rail`)
- **Rooms:** entry, main (bar + stage), office, private room, storage.
- **NPC placement:** madam_rosalie_01 (office/main), bartender_sam_01 (bar), performer_lola_01 (stage, scheduled).
- **Interactive objects:** bar (social/order), stage (watch performance), office door (appointment with madam), private room (private meet).
- **Activities:** socialize, order drinks, watch performance, negotiate, recruit (eligible NPCs).
- **Objectives:** recruitment, crew management, client relationship.
- **Schedules:** performer on stage during `early_evening`/`evening`; bartender `morning`..`late_night`; madam `afternoon`..`evening`.
- **Security:** bouncer at entry (ambient); reputation not required; private room requires trust gate.
- **Persistence:** persistent NPCs saved; ambient crowd not saved.

### 6.2 Grand Orpheum — upscale venue (`int_venue_grand_orpheum`)
- **Rooms:** entry, main (lounge + stage), office, private room, storage, VIP balcony.
- **NPC placement:** performer_lola_01 (stage), client_eleanor_01 (VIP balcony, appointment).
- **Interactive objects:** lounge seating, stage, VIP rope, private room.
- **Activities:** socialize, client meet, negotiate, recruit.
- **Objectives:** recruitment, client relationship, negotiation.
- **Schedules:** evening only; reputation_gated entry.
- **Security:** reputation gate (rep ≥ 25); VIP balcony by appointment.
- **Persistence:** persistent NPCs saved.

### 6.3 Marlowe Hotel — hotel/motel (`int_hotel_marlowe`)
- **Rooms:** entry/lobby, front desk, hallway, private room, office.
- **NPC placement:** rival_pimp_deacon_01 (rotating), client_eleanor_01 (private meet).
- **Interactive objects:** front desk, private room door, lobby seating.
- **Activities:** private meet, negotiate, gather_info.
- **Objectives:** negotiation, client relationship, information gathering.
- **Schedules:** all hours; front desk staffed `morning`..`late_night`.
- **Security:** public lobby; private room requires key/appointment.
- **Persistence:** persistent NPCs saved.

### 6.4 Vance Holdings — business office (`int_office_vance_holdings`)
- **Rooms:** entry/reception, main office, private meeting room, storage.
- **NPC placement:** business_contact_dora_01 (main office).
- **Interactive objects:** desk, filing cabinet, phone, meeting table.
- **Activities:** business development, negotiate, manage, gather_info.
- **Objectives:** business development, negotiation, crew management.
- **Schedules:** `morning`..`afternoon`, weekdays; appointment access.
- **Security:** appointment required; reception gate.
- **Persistence:** persistent NPC saved.

## 7. NPC placement rules (proposed)

- Persistent NPCs are placed at their scheduled location block; off-schedule they are not in the interior.
- Recruited crew NPCs are placed at crew-assigned locations or the player's base.
- Ambient NPCs (crowd, staff) are spawned client-side near players and not synchronized as individuals.
- NPCs never block doors or critical paths.

## 8. Interactive objects and activities (proposed)

| Object | Interaction | Career relevance |
|---|---|---|
| bar | order / social | relationship building |
| stage | watch performance | social, reputation |
| desk | manage / business | crew management, business dev |
| safe | access (gated) | business, negotiation |
| private room | private meet | client relationship, negotiation |
| phone | contact | information gathering |
| filing cabinet | search (gated) | investigation |

All interactions are voluntary and non-explicit.

## 9. Security and access control (proposed)

- `public`: any player may enter during operating hours.
- `reputation_gated`: server checks player reputation ≥ threshold before entry.
- `private` / `appointment`: server checks scheduled appointment or trust gate.
- Reputation and trust are server-authoritative; clients cannot bypass.

## 10. Persistence and multiplayer (summary)

- Interiors are instanced per party or per player group; capacity enforced by server.
- Persistent NPC state (relationship, schedule, crew status) is stored server-side and replicated to relevant clients.
- Ambient crowd is not replicated per-NPC.
- Database writes occur on state-changing interactions only (relationship change, recruitment, objective completion), not per-frame.
- Full detail: `LOCATION_001_MULTIPLAYER_AND_PERFORMANCE.md`.

## 11. Assumptions requiring owner approval

- All capacities, room templates, NPC placements, schedules, security gates, and access rules are proposed and not yet approved.
- Whether interiors use loaded/unloaded instancing vs persistent scenes is unapproved.
- Ambient crowd representation is unapproved.
