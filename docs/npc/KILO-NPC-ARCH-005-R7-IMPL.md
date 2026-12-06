# KILO-NPC-ARCH-005 — R7-FULL IMPLEMENTATION-READY SPECIFICATION (provisional)

## 1. Purpose, scope, terminology, boundaries
Design-only NPC recruitment/ownership for Pimp career. Server-authoritative, SQLite WAL FULL, single-writer Gateway. No runtime code.

## 2. Shard-scoped NPC identity and ownership
Ownership keyed by (shard_id, npc_id). Cooldowns keyed by (shard_id, player_id, npc_id, cooldown_type).

## 3. NPC roster and runtime state
Layer1 static identity/appearance. Layer2 static gameplay (skills, schedule, initial reputation). Layer3 runtime: NpcWorldState (shard,npc), NpcRelationshipState (shard,player,npc), CrewOwnershipState (shard,npc).

## 4. Recruitment eligibility and availability
Career, skill, reputation, relationship, schedule, location, NPC present, cooldown clear. Rechecked inside transaction.

## 5. Recruitment negotiation lifecycle (11 steps)
1 Validate (no tx)
2 Create NegotiationAttempt (BEGIN IMMEDIATE)
3 Negotiate (no tx, Influence Engine)
4 Resolve outcome
5 Accepted → BEGIN IMMEDIATE
6 Recheck ownership
7 Recheck attempt pending
8 Check expiration (UTC now < expires_at)
9 Recheck eligibility + cooldown
10 Consume attempt + update ownership + append history + sync cache (atomic)
11 COMMIT
Replicate after commit.

Two players racing: serialized by BEGIN IMMEDIATE; first commits wins; second rechecks ownership_status=recruited and rolls back → unavailable/already_recruited.

Abandoned pending attempts expire at expires_at (background sweeper or lazy on read).

## 6. Influence Engine integration
Multi-stage negotiation, pressure/leverage/timing, one attempt per negotiation. ask_for_time = terminal (requires new attempt later). Outside DB transaction.

## 7. Recruitment attempts and attempt IDs
Unique attempt_id. Status pending/accepted/declined/timed_out/ask_for_time. Retry idempotent. Disconnect: attempt persists until expires_at.

## 8. Ownership state and append-only history
CrewOwnershipState authoritative current row per (shard_id, npc_id). OwnershipHistory append-only: (shard_id, npc_id, previous_owner, new_owner, event_type, timestamp). Atomic commit. Never delete history. Ownership statuses: recruited, departed, available, unavailable. At most one current owner per (shard,npc).

## 9. Cooldown persistence and canonical keys
Key (shard_id, player_id, npc_id, cooldown_type). Types: recruitment_declined, recruitment_failed, npc_refusal, departure, release. Durations [PROPOSED] pending owner approval. Server-authoritative UTC expiration. Persistent across disconnects/restarts.

## 10. NPC world-state cache and reconciliation
NpcWorldState.is_recruited persisted cache. CrewOwnershipState authoritative. Startup reconciliation repairs cache via transaction-safe updates (never changes authoritative ownership). Stale corrected by reading authoritative row.

## 11. Transaction boundaries and concurrency protection
Same as Section 5. SQLite BEGIN IMMEDIATE. First valid committed wins.

## 12. Reward processing
A. Single DB: BEGIN IMMEDIATE; mark objective completed; INSERT reward_event (status pending) with deterministic ID; if insert succeeded UPDATE balance; UPDATE ledger status applied; commit. Duplicate insert → no-op → rejected_duplicate (API response).
B. Separate DBs: Objective DB atomic completion+outbox; Reward DB idempotent consume+apply; delivery confirmation.

reward_event_id = (shard_id, player_id, objective_id, completion_instance_sequence). Covers currency, XP, reputation, items.

## 13. Objective outbox and cross-database recovery
Full schema below. States: pending, processing, delivered, failed. Retry/idempotent. Crash recovery via reconciliation.

## 14. Ten-scenario crash-recovery matrix
1. Crash before tx: nothing written; attempt pending.
2. Crash during tx: WAL atomicity; rollback.
3. Crash after commit: durable; client notified on reconnect.
4. Duplicate submission: second rejected; no duplicate.
5. Expired attempt: reconciled to timed_out.
6. Concurrent recruitment: first wins; second rejected.
7. Crash after objective before reward: outbox pending; reconcile.
8. Crash after reward before outbox confirm: reward applied; outbox redelivered idempotently.
9. Duplicate delivery: uniqueness prevents duplicate balance.
10. Stale cache after restart: reconciled.

## 15. NPC release, departure, permanent ineligibility
Departure sets departed, retains history, resumes normal behavior. Re-recruitment after cooldown+fresh eligibility. Permanent unavailable if applicable.

## 16. API contracts and response statuses
accepted, declined, timed_out, ask_for_time, unavailable, already_recruited, rejected_duplicate.

## 17. Database schemas
### CrewOwnershipState
CREATE TABLE CrewOwnershipState (
  shard_id TEXT NOT NULL,
  npc_id TEXT NOT NULL,
  owning_player_id TEXT,
  ownership_status TEXT NOT NULL CHECK(ownership_status IN ('recruited','departed','available','unavailable')),
  recruitment_timestamp INTEGER,
  crew_role TEXT,
  loyalty REAL,
  morale REAL,
  PRIMARY KEY (shard_id, npc_id)
);

### OwnershipHistory
CREATE TABLE OwnershipHistory (
  history_id INTEGER PRIMARY KEY AUTOINCREMENT,
  shard_id TEXT NOT NULL,
  npc_id TEXT NOT NULL,
  previous_owner TEXT,
  new_owner TEXT,
  event_type TEXT NOT NULL,
  timestamp INTEGER NOT NULL
);
CREATE INDEX idx_oh_shard_npc ON OwnershipHistory(shard_id, npc_id);

### recruitment_cooldowns
CREATE TABLE recruitment_cooldowns (
  shard_id TEXT NOT NULL,
  player_id TEXT NOT NULL,
  npc_id TEXT NOT NULL,
  cooldown_type TEXT NOT NULL,
  expires_at INTEGER NOT NULL,
  created_at INTEGER NOT NULL,
  reason TEXT,
  PRIMARY KEY (shard_id, player_id, npc_id, cooldown_type)
);

### NegotiationAttempt
CREATE TABLE NegotiationAttempt (
  attempt_id TEXT PRIMARY KEY,
  shard_id TEXT NOT NULL,
  npc_id TEXT NOT NULL,
  player_id TEXT NOT NULL,
  status TEXT NOT NULL CHECK(status IN ('pending','accepted','declined','timed_out','ask_for_time')),
  created_at INTEGER NOT NULL,
  expires_at INTEGER NOT NULL
);
CREATE INDEX idx_na_shard_npc ON NegotiationAttempt(shard_id, npc_id);

### RewardLedger
CREATE TABLE RewardLedger (
  reward_event_id TEXT PRIMARY KEY,
  shard_id TEXT NOT NULL,
  player_id TEXT NOT NULL,
  objective_id TEXT NOT NULL,
  completion_instance_sequence INTEGER NOT NULL,
  event_type TEXT NOT NULL,
  reward_amount INTEGER NOT NULL,
  reward_currency TEXT NOT NULL,
  status TEXT NOT NULL CHECK(status IN ('pending','applied')),
  created_at INTEGER NOT NULL,
  applied_at INTEGER,
  source_transaction_id TEXT
);
CREATE UNIQUE INDEX idx_rl_unique ON RewardLedger(shard_id, player_id, objective_id, completion_instance_sequence);

### NpcWorldState
CREATE TABLE NpcWorldState (
  shard_id TEXT NOT NULL,
  npc_id TEXT NOT NULL,
  is_recruited INTEGER NOT NULL DEFAULT 0,
  mutable_reputation REAL,
  current_location TEXT,
  schedule_state TEXT,
  PRIMARY KEY (shard_id, npc_id)
);

### ObjectiveOutbox
CREATE TABLE ObjectiveOutbox (
  event_id TEXT PRIMARY KEY,
  shard_id TEXT NOT NULL,
  objective_id TEXT NOT NULL,
  player_id TEXT NOT NULL,
  reward_amount INTEGER NOT NULL,
  reward_currency TEXT NOT NULL,
  status TEXT NOT NULL CHECK(status IN ('pending','processing','delivered','failed')),
  created_at INTEGER NOT NULL,
  delivered_at INTEGER
);
CREATE INDEX idx_oo_status ON ObjectiveOutbox(status);

Objective DB owns ObjectiveOutbox and NegotiationAttempt (if separate). Reward DB owns RewardLedger and balance. Gateway single DB owns all if unified.

## 18. Server authority and multiplayer security
RPC validation, server-authoritative transitions, session auth, attempt ownership validation, anti-replay, rate limits, shard validation, duplicate handling. Clients never modify ownership/balances/XP/reputation/ledgers.

## 19. Performance and NPC simulation
Ambient NPCs not all persistent. Simulation distance, schedule updates, interior load/unload, shared instances. 100 players/shard.

## 20. Test plan and acceptance criteria
Tests: two players race; repeated attempt ID; expired attempt; disconnect during negotiation; restart during pending; crash before commit; crash after commit; duplicate reward; outbox retry; cache mismatch; release/re-recruit; cooldown persistence. Verify persisted state and no duplicate ownership/rewards.

## 21. Assumptions, dependencies, unresolved decisions
Unresolved: faction IDs, WorldReputationState justification, single vs separate DB, npc_roster.gd missing, npc_builder branching, NPC values, re-recruitment thresholds, cooldown periods, ownership lapse. All [PROPOSED] pending owner approval.

## Correction traceability
Group 1 → 9,17. Group 2 → 8,17. Group 3 → 10. Group 4 → 12. Group 5 → 12,13. Group 6 → 5,7,15. Group 7 → 5,13,20. Group 8 → all.

## 20-item self-review checklist
1 Cooldown key canonical — Section 9
2 Ownership history separate — Section 8
3 Cache reconciliation safe — Section 10
4 Reward event ID includes shard — Section 12
5 Recruitment uses attempt_id — Section 12
6 Reward duplication prevention — Section 12
7 ask_for_time terminal — Section 7
8 Canonical ownership statuses — Section 8
9 11-step transaction — Section 5
10 First valid wins — Section 5,11
11 BEGIN IMMEDIATE — Section 5
12 Eligibility recheck — Section 5
13 Expiration check UTC — Section 5
14 Attempt pending recheck — Section 5
15 Cache sync in tx — Section 5,10
16 Outbox schema included — Section 17
17 Outbox states — Section 13
18 Idempotent delivery — Section 13
19 Crash recovery 10 scenarios — Section 14
20 Labels consistent — throughout

## Unresolved assumptions
1. Faction IDs unknown — blocks faction reputation. Need faction design.
2. WorldReputationState justification unknown — optional; need gameplay requirement.
3. Single vs separate DB unknown — affects outbox necessity. Need deployment decision.
4. npc_roster.gd missing — blocks npc_builder. Need owner approval to create.
5. npc_builder branching on boss_female_01 — needs Ziva change. Need approval.
6. NPC values unknown — all [PROPOSED].
7. Re-recruitment thresholds unknown — [PROPOSED].
8. Cooldown periods unknown — [PROPOSED].
9. Ownership lapse unknown — [PROPOSED].

No runtime code changed. Documentation only. Awaiting owner review.
(End of file)
