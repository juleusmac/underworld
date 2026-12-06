# LOCATION-001 OWNER DECISIONS REQUIRED

**Status:** Proposed design documentation (pending owner approval)
**Career scope:** Pimp (career 1 of 8)
**Branch/commit:** `kilo/location-001` @ `e348dcb`
**Revision:** R2 — NPC architecture corrections

## 1. Purpose

Lists every decision in LOCATION-001 that requires owner approval before implementation begins. Revision 2 adds decisions for the three-layer architecture, visual-build variant, per-player relationship model, recruitment ownership, and skills/attributes/potential separation. Nothing here is approved by virtue of being documented.

## 2. Decisions required

| # | Area | Decision | Options / notes |
|---|------|----------|-----------------|
| 1 | Runtime implementation | Approve creation of `data/npcs/npc_roster.gd` implementing the proposed three-layer `NpcRoster.NPCS` schema | Yes / No / revise schema first |
| 2 | NPC roster values | Approve all NPC names, IDs, roles, skills, attributes, potentials, relationships, thresholds, schedules, and appearances | All currently proposed, none approved |
| 3 | Three-layer architecture | Approve separation of Identity/Appearance, Definition/Gameplay, and Persistent State layers | Yes / No / revise |
| 4 | Visual build variant | Approve `visual_build_variant` field (`standard`/`dress`) replacing key-based branching | Yes / No / revise |
| 5 | npc_builder.gd change | Approve Ziva's required change to branch on `visual_build_variant` instead of `npc_key == "boss_female_01"` | Yes / No / defer |
| 6 | Location directory | Approve district names, location IDs, capacities, access rules, reputation requirements, time-of-day values | All proposed; districts Hydro-validated |
| 7 | Interior requirements | Approve room templates, capacities, NPC placements, schedules, security gates | All proposed |
| 8 | Objective catalog | Approve objective IDs, skill thresholds, rewards, cooldowns, time limits | All proposed |
| 9 | Shared framework | Approve the five objective families and career-variation data model | Proposed |
| 10 | Shared registry | Approve registry data structure and `careers`/`interactions_by_career` fields | Proposed; districts Hydro-validated |
| 11 | Multiplayer/performance | Approve simulation distance, capacity caps, write batching, replication targets | Requires load testing before confirming 100 players/shard |
| 12 | Trust/relationship gates | Approve per-player trust/relationship/reputation thresholds per interaction | All proposed |
| 13 | Relationship data model | Approve per-player relationship table structure and progression tiers | Proposed |
| 14 | Recruitment ownership | Approve recruitment ownership rules, duplicate prevention, departure/re-availability | Proposed |
| 15 | Skills/attributes/potential | Approve separation of NPC skills, attributes, and potential; distinction from player skills | Proposed |
| 16 | NPC persistence | Approve persistent vs ambient classification per NPC and persistence fields | Proposed |
| 17 | Career sequencing | Approve Pimp first, then next career only after Pimp approval | Established intent |
| 18 | Content boundaries | Re-affirm: adult, voluntary, consensual, non-explicit; no trafficking/coercion/forced recruitment/underage | Established constraint |

## 3. Dependencies on approval

- No production gameplay code may be written until items 1, 2, 3, 4, 6, 7, 8, 12, 14, 15, and 16 are approved.
- Item 5 (npc_builder.gd change) is a Ziva implementation task; approval enables it but is not part of this documentation assignment.
- Item 11 (100 players/shard) requires a load test before the target can be claimed.
- Items 9 and 10 affect future careers; approval unblocks Pimp but should be reviewed with the multi-career plan in mind.

## 4. Items NOT requiring owner approval (documentation only)

- This entire assignment is documentation. No runtime scripts were modified.
- `data/npcs/npc_builder.gd` is intentionally left unchanged.
- No graphics, Blender, GLB, terrain, materials, lighting, shader, Hydro, renderer, or physics changes.
- No changes to Ziva, Neon, or Hydro files.

## 5. How to approve

Owner review of `PIMP_001_NPC_ROSTER_PROPOSAL.md`, `PIMP_001_NPC_RELATIONSHIP_DATA_MODEL.md`, `PIMP_001_RECRUITMENT_OWNERSHIP_RULES.md`, plus this document, then written approval of items 1–18. Approved values should be moved from "proposed" to "established" before implementation.
