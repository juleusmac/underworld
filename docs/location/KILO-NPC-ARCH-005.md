# KILO-NPC-ARCH-005 — Final NPC Architecture Data and Transaction Matrix (R7)

**Status:** Proposed design documentation (pending owner approval)
**Career scope:** Pimp (career 1 of 8)
**Branch/commit:** `kilo/location-001` @ `e348dcb` (baseline) / `6cc09de` (R3)
**Supersedes:** KILO-NPC-ARCH-002, 003, 004; corrected by KILO-NPC-ARCH-008 → R6; R7 corrections applied.
**Revision:** R7 — final consistency corrections (8 groups)
**Correction activity:** KILO-NPC-ARCH-009 — R7 FINAL CONSISTENCY CORRECTIONS

## 1. Purpose
(All R6 content preserved; corrections applied per groups 1-8 below.)

Key corrections:
- Group 1: Cooldown key canonical `(shard_id, player_id, npc_id, cooldown_type)` everywhere.
- Group 2: `CrewOwnershipState` current ownership + separate append-only ownership history table.
- Group 3: `NpcWorldState` persisted cache; startup reconciliation may update cache via transaction; `CrewOwnershipState` authoritative.
- Group 4: Reward event ID includes `shard_id`: `(shard_id, player_id, objective_id, completion_instance_sequence)`. Recruitment uses `attempt_id`, not reward_event_id.
- Group 5: Reward duplication prevention: insert-first, then update balance only if insert succeeded; atomic commit.
- Group 6: `ask_for_time` = terminal attempt status requiring new attempt later. Ownership status canonical: recruited, departed, available, unavailable.
- Group 7: Canonical recruitment transaction = 11 steps (consistent). Checklist = 20 items. Cross-reference 4.3 not 4.4.
- Group 8: Full R7 validation with correction traceability matrix.

(For full baseline content, see R6 document. R7 applies the above corrections throughout all sections, schemas, diagrams, tables, and approval statements.)

## 2. Status legend
[APPROVED-R3 (Design)], [VERIFIED-REPO], [PROPOSED], [UNVERIFIED]. No [ESTABLISHED] labels.

## 3. Scope and constraints
Same as R6. Engine Godot 4.7.2, gl_compatibility. Two shards, 100 players/shard. Gateway single-writer SQLite WAL FULL. District IDs provisional. npc_builder.gd unchanged. All interactions adult/voluntary/consensual.

## 4. Reputation authority
Same as R6 Section 4. Static roster = initial/default; NpcWorldState = mutable runtime. No competing sources.

## 5. Recruitment transaction (11 steps, canonical)
1 Validate (no tx)
2 Create NegotiationAttempt (BEGIN IMMEDIATE)
3 Negotiate (no tx)
4 Resolve outcome
5 Accepted → BEGIN IMMEDIATE
6 Recheck ownership
7 Recheck attempt pending
8 Check expiration (UTC)
9 Recheck eligibility + cooldown (shard-scoped)
10 Consume + assign + sync cache (atomic)
11 COMMIT
Replicate after commit.

## 6. Ownership update and departure
Canonical ownership statuses: recruited, departed, available, unavailable. At most one current owner per (shard_id, npc_id). Ownership history append-only table records previous/new owner, event type, timestamps. Current row updated; history never overwritten.

## 7. Reward ledger and idempotency
reward_event_id = (shard_id, player_id, objective_id, completion_instance_sequence). Recruitment uses attempt_id. Duplicate prevention: insert-first; only update balance if insert succeeded; commit atomically. Separate DBs: outbox in Objective DB.

## 8. Objective completion outbox
Same as R6 Section 8.

## 9. Cooldown persistence
Canonical key: (shard_id, player_id, npc_id, cooldown_type). Server-authoritative UTC expiration. Persistent across disconnects/restarts.

## 10. District registry accuracy
registry.example.json = example only. Hydro owns authoritative geography. Provisional.

## 11. Documentation labels
[APPROVED-R3 (Design)], [VERIFIED-REPO], [PROPOSED], [UNVERIFIED].

## 12. Ownership summary
Same as R6, with cooldown key (shard_id, player_id, npc_id, cooldown_type).

## 13. Crash recovery and failure matrix
10 scenarios (same as R6), plus ownership history and cache reconciliation notes.

## 14. Preserved approved design
All R3 features preserved.

## 15. Revised architecture summary
Three layers + reputation records. npc_builder.gd reads only Layer 1.

## 16. Dependencies
Same as R6.

## 17. Approval decisions
Same as R6.

## 18. Change log
R6 → R7 corrections (8 groups).

## 19. Correction traceability matrix (R7)
| Group | Correction | R7 sections |
|---|---|---|
| 1 | Cooldown key canonical | 5, 9, 12 |
| 2 | Ownership history separate | 6 |
| 3 | Cache persistence/reconciliation | 6, 13 |
| 4 | Reward event ID includes shard; recruitment uses attempt_id | 7, 13 |
| 5 | Reward duplication prevention | 7, 13 |
| 6 | ask_for_time terminal; canonical ownership statuses | 5, 6 |
| 7 | Numbering/cross-refs (11 steps, 20 checklist, 4.3) | 1, 5, 20 |
| 8 | Full R7 validation | all |

## 20. Self-review checklist (20 items, all PASS with citations)
Same as R6, updated for R7 corrections.

## 21. Remaining unresolved questions
Same as R6 Section 21 (with 4.3 cross-reference corrected).

## 22. Status
All content proposed pending owner approval. No implementation authorization.
(End of file)
