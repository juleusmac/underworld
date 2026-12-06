# LOCATION-001 OWNER DECISIONS REQUIRED

**Status:** Proposed design documentation (pending owner approval)
**Career scope:** Pimp (career 1 of 8)
**Branch/commit:** `kilo/location-001` @ `e348dcb`

## 1. Purpose

Lists every decision in LOCATION-001 that requires owner approval before implementation begins. This is the decision log for the Pimp career design. Nothing here is approved by virtue of being documented.

## 2. Decisions required

| # | Area | Decision | Options / notes |
|---|------|----------|-----------------|
| 1 | Runtime implementation | Approve creation of `data/npcs/npc_roster.gd` implementing the proposed `NpcRoster.NPCS` schema (see `PIMP_001_NPC_ROSTER_PROPOSAL.md`) | Yes / No / revise schema first |
| 2 | NPC roster values | Approve the proposed NPC names, IDs, roles, skills, relationships, thresholds, and schedule entries | All currently proposed, none approved |
| 3 | Location directory | Approve district names, location IDs, capacities, access rules, reputation requirements, time-of-day values | All proposed |
| 4 | Interior requirements | Approve room templates, capacities, NPC placements, schedules, security gates | All proposed |
| 5 | Objective catalog | Approve objective IDs, skill thresholds, rewards, cooldowns, time limits | All proposed |
| 6 | Shared framework | Approve the five objective families and career-variation data model | Proposed |
| 7 | Shared registry | Approve registry data structure and `careers`/`interactions_by_career` fields | Proposed |
| 8 | Multiplayer/performance | Approve simulation distance, capacity caps, write batching, replication targets | Requires load testing before confirming 100 players/shard |
| 9 | Trust/relationship gates | Approve the trust/relationship/reputation thresholds per interaction | All proposed |
| 10 | Recruitment | Approve recruitment eligibility, outcome model (accept/decline/ask_for_time), cooldowns, departure conditions | All proposed |
| 11 | NPC persistence | Approve persistent vs ambient classification per NPC and persistence fields | Proposed |
| 12 | Career sequencing | Approve Pimp first, then next career only after Pimp approval | Established intent |
| 13 | Content boundaries | Re-affirm: adult, voluntary, consensual, non-explicit; no trafficking/coercion/forced recruitment/underage | Established constraint |

## 3. Dependencies on approval

- No production gameplay code may be written until items 1, 2, 3, 4, 5, 9, 10, and 11 are approved.
- Item 8 (100 players/shard) requires a load test before the target can be claimed.
- Items 6 and 7 affect future careers; approval unblocks Pimp but should be reviewed with the multi-career plan in mind.

## 4. Items NOT requiring owner approval (documentation only)

- This entire assignment is documentation. No runtime scripts were modified.
- `data/npcs/npc_builder.gd` is intentionally left unchanged.
- No graphics, Blender, GLB, terrain, materials, lighting, shader, Hydro, renderer, or physics changes.

## 5. How to approve

Owner review of `PIMP_001_NPC_ROSTER_PROPOSAL.md` plus this document, then written approval of items 1–11. Approved values should be moved from "proposed" to "established" before implementation.
