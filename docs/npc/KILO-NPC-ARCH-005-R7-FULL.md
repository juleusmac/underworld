# KILO-NPC-ARCH-005 — Reconstructed NPC Recruitment and Ownership Architecture (R7-FULL)

**Status:** Proposed design documentation (pending owner approval)
**Career scope:** Pimp (career 1 of 8)
**Branch:** kilo/npc-arch-r7-reconstruction
**Revision:** R7-FULL — reconstructed (original R6 source lost)
**Labels:** [APPROVED-R3 (Design)], [VERIFIED-REPO], [PROPOSED], [UNVERIFIED]

## 1. Purpose, scope, terminology, boundaries
Design-only. NPC recruitment/ownership for Pimp career. Server-authoritative, SQLite WAL FULL, single-writer Gateway. No runtime code.

## 2. Shard-scoped NPC identity and ownership
Ownership keyed by (shard_id, npc_id). Cooldowns keyed by (shard_id, player_id, npc_id, cooldown_type). No global ownership key.

## 3. NPC roster and runtime state
Layer 1 static identity/appearance (npc_builder reads). Layer 2 static gameplay data (skills, schedule, initial reputation). Layer 3 runtime: NpcWorldState (shard,npc), NpcRelationshipState (shard,player,npc), CrewOwnershipState (shard,npc).

## 4. Recruitment eligibility and availability
Career, skill, reputation, relationship, schedule, location, NPC present, cooldown clear. Rechecked inside transaction.

## 5. Recruitment negotiation lifecycle
Validate → create attempt (BEGIN IMMEDIATE) → negotiate (no tx) → resolve → if accepted BEGIN IMMEDIATE → recheck ownership/attempt/expiration/eligibility → consume+assign+sync cache → commit → replicate.

## 6. Influence Engine integration
Multi-stage negotiation with pressure, leverage, timing. One attempt per negotiation. Dialogue + interactive gameplay. Outside DB transaction.

## 7. Recruitment attempts and attempt IDs
Unique attempt_id (UUID/shard prefix). Status: pending/accepted/declined/timed_out/ask_for_time. ask_for_time = terminal (requires new attempt later). Expiration UTC. Retry idempotent.

## 8. Ownership state and append-only history
CrewOwnershipState authoritative current row per (shard_id, npc_id). Separate append-only ownership history table records previous/new owner, event type, timestamps. Atomic commit. Never delete history.

## 9. Cooldown persistence and canonical keys
Key (shard_id, player_id, npc_id, cooldown_type). Server-authoritative UTC expiration. Persistent across disconnects/restarts.

## 10. NPC world-state cache and reconciliation
NpcWorldState.is_recruited is persisted denormalized cache. CrewOwnershipState authoritative. Startup reconciliation repairs cache via transaction-safe updates; never changes authoritative ownership. Stale values corrected by reading authoritative row.

## 11. Transaction boundaries and concurrency
SQLite BEGIN IMMEDIATE serializes. First valid committed transaction wins. Second rejected at ownership recheck. Negotiation outside tx. Rechecks inside tx.

## 12. Reward processing and deterministic event IDs
reward_event_id = (shard_id, player_id, objective_id, completion_instance_sequence). Sequence created at completion, persisted, reused on retry. Recruitment uses attempt_id, not reward_event_id. Duplicate prevention: insert-first; update balance only if insert succeeded; commit atomically.

## 13. Objective outbox and cross-database recovery
Outbox in Objective DB if separate. Atomic completion+outbox. Reward DB consumes idempotently. Delivery confirmed. Retry survives crashes.

## 14. Disconnect, restart, retry, crash recovery
10-scenario matrix: before tx, during tx, after commit, duplicate submission, expired, concurrent, crash after objective before reward, crash after reward before outbox confirm, duplicate delivery, stale cache.

## 15. NPC release, departure, permanent ineligibility
Statuses: recruited, departed, available, unavailable. Departure sets departed, retains history, resumes normal behavior. Re-recruitment after cooldown+fresh eligibility. No two current owners per (shard,npc).

## 16. API contracts and response statuses
accepted, declined, timed_out, ask_for_time, unavailable, already_recruited, rejected_duplicate (API response only).

## 17. Database schemas, indexes, uniqueness
CrewOwnershipState (shard_id, npc_id) PK. OwnershipHistory append-only. recruitment_cooldowns (shard_id, player_id, npc_id, cooldown_type) PK. NegotiationAttempt (attempt_id) PK. RewardLedger (reward_event_id) PK. NpcWorldState (shard_id, npc_id) PK.

## 18. Server authority and multiplayer security
Server sole writer. Clients never write state. Gateway single-writer. No client authority over balances/ownership.

## 19. Performance and NPC simulation
Ambient NPCs not all persistent. Simulation distance, schedule updates, interior load/unload, shared instances. 100 players/shard.

## 20. Testing strategy and acceptance criteria
Unit/integration tests for transaction safety, idempotency, concurrency, crash recovery, cache reconciliation.

## 21. Assumptions, dependencies, unresolved decisions, change history
Unresolved: faction IDs, WorldReputationState justification, single vs separate DB, npc_roster.gd missing, npc_builder branching, NPC values, re-recruitment thresholds, cooldown periods, ownership lapse. All proposed pending owner approval.

## Correction traceability
Group 1 → 2,9,17. Group 2 → 8,17. Group 3 → 10. Group 4 → 12. Group 5 → 12,13. Group 6 → 5,7,15. Group 7 → 5,13,20. Group 8 → all.

Note: This is a reconstructed document. Original R6 source was lost; content rebuilt from approved R3 decisions, R6 review findings, and R7 correction groups. Reconstructed material labeled [PROPOSED] where not verified.
(End of file)
