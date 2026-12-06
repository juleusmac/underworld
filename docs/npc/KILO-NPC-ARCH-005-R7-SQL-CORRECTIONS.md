# KILO-NPC-ARCH-005 — R7 CRITICAL SQL CORRECTIONS (provisional)

## 1. CrewOwnershipState CHECK constraint
CHECK ((ownership_status='recruited' AND owning_player_id IS NOT NULL) OR (ownership_status IN ('departed','available','unavailable') AND owning_player_id IS NULL))

## 2. NegotiationAttempt partial unique index
CREATE UNIQUE INDEX idx_na_active ON NegotiationAttempt(shard_id, player_id, npc_id) WHERE status='pending';
Rejects duplicate pending attempts by same player for same NPC in same shard. Response: rejected_duplicate (API response).

## 3. Recruitment transaction (11 steps, conditional)
UPDATE NegotiationAttempt SET status='accepted' WHERE attempt_id=? AND shard_id=? AND player_id=? AND status='pending' AND expires_at>?;
Affected rows must = 1 else abort.
Session validation: player_id and shard_id must match authenticated session.
Ownership UPSERT on (shard_id, npc_id) allowed only when existing status IN ('available','departed'). Affected rows must = 1 else rollback (including attempt transition and history).
Append-only OwnershipHistory insert atomic.

Race: losing player's conditional update affects 0 rows → rollback → unavailable/already_recruited.

## 4. ObjectiveOutbox fields
Add: completion_instance_sequence INTEGER NOT NULL; retry_count INTEGER NOT NULL DEFAULT 0; locked_until INTEGER; last_error TEXT.
Deterministic event identity: (shard_id, player_id, objective_id, completion_instance_sequence).
Lease: atomic conditional claim WHERE status='pending' AND (locked_until IS NULL OR locked_until < now). Retry limits/backoff [PROPOSED]. Terminal failure after N retries.

## 5. PlayerBalance/inventory schema
Reference existing verified repo schema if present; do not invent. Transaction boundary: balance/inventory update + ledger status='applied' atomic; if update fails, ledger stays pending.

## 6. Cooldown trigger matrix
| Outcome | cooldown_type | Written? | Subject | Duration status |
| declined | recruitment_declined | yes | player+npc | [PROPOSED] |
| timed_out | recruitment_failed | yes | player+npc | [PROPOSED] |
| ask_for_time | ask_for_time | yes | player+npc | [PROPOSED] |
| departed | departure | yes | npc | [PROPOSED] |
| release | release | yes | npc | [PROPOSED] |
| accepted | none | no | - | n/a |

Canonical key: (shard_id, player_id, npc_id, cooldown_type).

## 7. Crash recovery (10 scenarios, updated)
Includes: processing outbox row, lease expiration, retry by another worker, duplicate delivery, permanent retry exhaustion. Before/after DB state documented. Recruitment recovery uses attempt_id + shard/npc/player identity, never reward_event_id.

## 8. Validation
All tables constrained/indexed; transactions explicit commit/rollback; conditional writes check affected rows; history not overwritable; reward duplicates can't change balances; separate DBs don't claim distributed atomicity; cross-refs and 20-item checklist accurate.

Documentation only. No runtime code. No migrations. Awaiting owner review.
