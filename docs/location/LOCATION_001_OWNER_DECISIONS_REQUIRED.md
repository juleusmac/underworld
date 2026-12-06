# LOCATION-001 OWNER DECISIONS REQUIRED

**Status:** Proposed design documentation (pending owner approval)
**Career scope:** Pimp (career 1 of 8)
**Branch/commit:** `kilo/location-001` @ `e348dcb` (baseline) / `6cc09de` (R3)
**Revision:** R3 — final data model corrections

## 1. Purpose

Lists every decision in LOCATION-001 that requires owner approval before implementation begins. Revision 3 adds decisions for the three-layer state separation, authoritative recruitment ownership, visual-build compatibility, consolidated skills/potential, and Rosalie's non-recruitable classification. Nothing here is approved by virtue of being documented.

## 2. R3 change summary

Revision 3 resolved the following data-model and compatibility conflicts identified in the owner review of R2:

| # | Correction | What changed |
|---|-----------|--------------|
| 1 | Three-layer architecture | Clearly separated Layer 1 (shared identity/appearance), Layer 2 (shared definition), Layer 3 (persistent runtime state split into world state, player-NPC relationship state, and crew ownership state). |
| 2 | Authoritative recruitment ownership | The crew ownership record (Layer 3c) is now the single source of truth for recruitment ownership. The player-NPC relationship record no longer independently controls ownership. |
| 3 | World state vs relationship state | `current_location` and `schedule_state` moved OUT of per-player relationship records into shared NPC world state. One shared schedule/location per NPC per shard. |
| 4 | Loyalty and morale | Loyalty and morale now belong exclusively to the crew ownership record (owning player only). One player's crew management cannot affect another player's relationship record. |
| 5 | Skills and potential consolidated | One `skills` structure with `current` + `potential` per skill (Game, Mouthpiece, Negotiation, Networking, Leadership). Removed duplicated `game_potential`/`mouthpiece_potential` top-level fields. Player skills kept separate from NPC skills. |
| 6 | Visual-build compatibility | Documented the ACTUAL `npc_builder.gd` behavior (branches on `npc_key == "boss_female_01"`, not on `visual_build_variant`). Identified the Lola conflict (`performer_lola_01` declared `dress` but script would give standard build). Required Ziva change documented, not implemented. |
| 7 | Roster revisions | Rosalie reclassified as non-recruitable business contact / venue operator / recruitment referral source. Lola and Jessie remain the initial recruitable NPCs. Deacon remains non-recruitable rival. Sam/Miles = information contacts. Dora/Tony = business contacts. Eleanor = recurring adult client. Harold = landlord/property contact. All appearances completed with valid Godot colors; no TBD. |
| 8 | Multiplayer clarification | One shared NPC supports 100 players without duplicate world NPCs, duplicate ownership, duplicate schedules, conflicting interactions, unnecessary DB writes, or exposed private relationship data. |
| 9 | Metadata | Baseline commit `e348dcb` distinguished from latest revision commit `6cc09de`. R3 change summary added. |

## 3. Decisions required

| # | Area | Decision | Options / notes |
|---|------|----------|-----------------|
| 1 | Runtime implementation | Approve creation of `data/npcs/npc_roster.gd` implementing the proposed three-layer `NpcRoster.NPCS` schema | Yes / No / revise schema first |
| 2 | NPC roster values | Approve all NPC names, IDs, roles, skills, attributes, potentials, relationships, thresholds, schedules, and appearances | All currently proposed, none approved |
| 3 | Three-layer architecture | Approve separation of Identity/Appearance, Definition/Gameplay, and Persistent Runtime State (world / relationship / crew) | Yes / No / revise |
| 4 | Authoritative recruitment ownership | Approve crew ownership record as single source of truth; relationship record does not control ownership | Yes / No / revise |
| 5 | World vs relationship state separation | Approve `current_location`/`schedule_state` in shared world state only, not in per-player relationship records | Yes / No / revise |
| 6 | Loyalty/morale placement | Approve loyalty and morale in crew ownership record only (owning player) | Yes / No / revise |
| 7 | Consolidated skills/potential | Approve one `skills` structure with `current`+`potential` per skill; player skills separate from NPC skills | Yes / No / revise |
| 8 | Visual build variant | Approve `visual_build_variant` field (`standard`/`dress`) | Yes / No / revise |
| 9 | npc_builder.gd change | Approve Ziva's required change to branch on `visual_build_variant` instead of `npc_key == "boss_female_01"` | Yes / No / defer (implementation task, not this assignment) |
| 10 | Location directory | Approve district names, location IDs, capacities, access rules, reputation requirements, time-of-day values | All proposed; districts Hydro-validated |
| 11 | Interior requirements | Approve room templates, capacities, NPC placements, schedules, security gates | All proposed |
| 12 | Objective catalog | Approve objective IDs, skill thresholds, rewards, cooldowns, time limits | All proposed |
| 13 | Shared framework | Approve the five objective families and career-variation data model | Proposed |
| 14 | Shared registry | Approve registry data structure and `careers`/`interactions_by_career` fields | Proposed; districts Hydro-validated; no data duplication |
| 15 | Multiplayer/performance | Approve simulation distance, capacity caps, write batching, replication targets | Requires load testing before confirming 100 players/shard |
| 16 | Trust/relationship gates | Approve per-player trust/relationship/reputation thresholds per interaction | All proposed |
| 17 | Relationship data model | Approve per-player relationship table structure and progression tiers | Proposed |
| 18 | Recruitment ownership rules | Approve recruitment ownership, duplicate prevention, departure/re-availability, durability across disconnects/restarts/inactivity | Proposed |
| 19 | NPC persistence | Approve persistent vs ambient classification per NPC and persistence fields | Proposed |
| 20 | Career sequencing | Approve Pimp first, then next career only after Pimp approval | Established intent |
| 21 | Content boundaries | Re-affirm: adult, voluntary, consensual, non-explicit; no trafficking/coercion/forced recruitment/underage | Established constraint |

## 4. Dependencies on approval

- No production gameplay code may be written until items 1, 2, 3, 4, 5, 6, 7, 8, 10, 11, 12, 16, 18, and 19 are approved.
- Item 9 (npc_builder.gd change) is a Ziva implementation task; approval enables it but is not part of this documentation assignment.
- Item 15 (100 players/shard) requires a load test before the target can be claimed.
- Items 13 and 14 affect future careers; approval unblocks Pimp but should be reviewed with the multi-career plan in mind.

## 5. Items NOT requiring owner approval (documentation only)

- This entire assignment is documentation. No runtime scripts were modified.
- `data/npcs/npc_builder.gd` is intentionally left unchanged.
- `data/npcs/npc_roster.gd` is NOT created in this assignment.
- No graphics, Blender, GLB, terrain, materials, lighting, shader, Hydro, renderer, or physics changes.
- No changes to Ziva, Neon, or Hydro files.

## 6. Remaining unresolved questions / conflicts requiring owner input

1. Should `NpcRoster.NPCS` hold only visual fields (Layer 1) with gameplay data in a separate registry, or the combined Layer 1+2 structure as proposed?
2. Is Rosalie's classification as non-recruitable business contact/venue operator acceptable?
3. Should `rival_pimp_deacon_01` ever be recruitable under any circumstance? (Proposed: never.)
4. Should Ziva's `npc_builder.gd` change (branch on `visual_build_variant`) be approved for a follow-up implementation task?
5. Should Lola remain the only `dress`-variant NPC, or should other NPCs use that variant?
6. Does ownership lapse after extended player inactivity? (Proposed: it does not.)
7. Re-recruitment thresholds after departure are unapproved; are they desired?
8. Cooldown periods after declined recruitment are unapproved; are they desired?

## 7. How to approve

Owner review of `PIMP_001_NPC_ROSTER_PROPOSAL.md`, `PIMP_001_NPC_RELATIONSHIP_DATA_MODEL.md`, `PIMP_001_RECRUITMENT_OWNERSHIP_RULES.md`, plus this document, then written approval of items 1–21. Approved values should be moved from "proposed" to "established" before implementation.
