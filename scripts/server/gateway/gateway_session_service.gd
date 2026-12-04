class_name GatewaySessionService
extends RefCounted
## Centralized session locking, join ticket handoff, duplicate-login prevention, and intra-shard city transfer.

const DEFAULT_TICKET_TTL_SECONDS := 30
const DEFAULT_LEASE_TTL_SECONDS := 45
const TOKEN_BYTES := 24

var _persistence: GatewayPersistence = null
var _city_registry: GatewayCityRegistry = null


func _init(persistence: GatewayPersistence, city_registry: GatewayCityRegistry = null) -> void:
	_persistence = persistence
	_city_registry = city_registry


func set_city_registry(city_registry: GatewayCityRegistry) -> void:
	_city_registry = city_registry


static func _generate_token() -> String:
	return Crypto.new().generate_random_bytes(TOKEN_BYTES).hex_encode()


func request_join_ticket(
	account_id: int,
	character_id: int,
	shard_id: String,
	city_id: String,
	ttl_seconds: int = DEFAULT_TICKET_TTL_SECONDS,
	now_ts: int = -1,
	shard_player_cap: int = WorldTopology.DEFAULT_SHARD_PLAYER_CAP
) -> Dictionary:
	if _persistence == null or not _persistence.is_ready():
		return {"ok": false, "error": "Gateway persistence is not ready."}

	var clean_shard := shard_id.strip_edges()
	var clean_city := city_id.strip_edges()
	if not WorldTopology.is_valid_shard_id(clean_shard):
		return {"ok": false, "code": "ERR_INVALID_SHARD", "error": "Invalid shard_id: %s" % shard_id}
	if not WorldTopology.is_valid_city_id(clean_city):
		return {"ok": false, "code": "ERR_INVALID_CITY", "error": "Invalid city_id: %s" % city_id}

	var ts := now_ts if now_ts >= 0 else int(Time.get_unix_time_from_system())
	if _city_registry != null and not _city_registry.is_city_available(clean_shard, clean_city, ts):
		return {
			"ok": false,
			"code": "ERR_CITY_UNAVAILABLE",
			"error": "Target city node %s/%s is currently unavailable." % [clean_shard, clean_city]
		}
	var expires_at := ts + maxi(5, ttl_seconds)
	var raw_ticket := _generate_token()
	var ticket_hash := raw_ticket.sha256_text()
	var lease_id := _generate_token()

	return _persistence.execute_write("request_join_ticket", func(store: SQLiteGatewayStore) -> Dictionary:
		if not store.execute("DELETE FROM session_leases WHERE expires_at <= ?;", [ts]):
			return {"ok": false, "error": store.get_last_error()}

		var acct_rows := store.query_rows("SELECT status FROM accounts WHERE id = ?;", [account_id])
		if acct_rows.is_empty():
			return {"ok": false, "code": "ERR_ACCOUNT_NOT_FOUND", "error": "Account not found."}
		if String(acct_rows[0]["status"]) != "active":
			return {"ok": false, "code": "ERR_ACCOUNT_DISABLED", "error": "Account is not active."}

		var char_rows := store.query_rows(
			"SELECT id, account_id, shard_id, current_city_id FROM characters WHERE id = ?;",
			[character_id]
		)
		if char_rows.is_empty():
			return {"ok": false, "code": "ERR_CHARACTER_NOT_FOUND", "error": "Character not found."}

		var ch: Dictionary = char_rows[0]
		if int(ch["account_id"]) != account_id:
			return {"ok": false, "code": "ERR_CHARACTER_OWNERSHIP", "error": "Character does not belong to account."}

		var dup_rows := store.query_rows(
			"SELECT character_id, shard_id, city_id, state FROM session_leases WHERE (character_id = ? OR account_id = ?) AND expires_at > ?;",
			[character_id, account_id, ts]
		)
		if not dup_rows.is_empty():
			var d: Dictionary = dup_rows[0]
			return {
				"ok": false,
				"code": "ERR_DUPLICATE_LOGIN",
				"error": "Account or character already holds an active lease in %s/%s (%s)." % [
					String(d["shard_id"]), String(d["city_id"]), String(d["state"])
				]
			}

		if String(ch["shard_id"]) != clean_shard:
			return {"ok": false, "code": "ERR_SHARD_MISMATCH", "error": "Character belongs to shard '%s', not '%s'." % [String(ch["shard_id"]), clean_shard]}
		if String(ch["current_city_id"]) != clean_city:
			return {"ok": false, "code": "ERR_CITY_MISMATCH", "error": "Character is currently located in '%s', not '%s'." % [String(ch["current_city_id"]), clean_city]}

		var pop_rows := store.query_rows(
			"SELECT COUNT(*) AS cnt FROM session_leases WHERE shard_id = ? AND expires_at > ?;",
			[clean_shard, ts]
		)
		var current_pop := int(pop_rows[0]["cnt"]) if not pop_rows.is_empty() else 0
		if current_pop >= shard_player_cap:
			return {"ok": false, "code": "ERR_SHARD_FULL", "error": "Official shard '%s' is at capacity (%d)." % [clean_shard, shard_player_cap]}

		var ins_ok := store.execute(
			"""INSERT INTO session_leases
			(character_id, account_id, lease_id, shard_id, city_id, join_ticket_hash, state, acquired_at, heartbeat_at, expires_at)
			VALUES (?, ?, ?, ?, ?, ?, 'pending_claim', ?, ?, ?);""",
			[character_id, account_id, lease_id, clean_shard, clean_city, ticket_hash, ts, ts, expires_at]
		)
		if not ins_ok:
			return {"ok": false, "error": store.get_last_error()}

		return {
			"ok": true,
			"join_ticket": raw_ticket,
			"lease_id": lease_id,
			"account_id": account_id,
			"character_id": character_id,
			"shard_id": clean_shard,
			"city_id": clean_city,
			"expires_at": expires_at
		}
	)


func claim_join_ticket(
	raw_ticket: String,
	shard_id: String,
	city_id: String,
	lease_ttl_seconds: int = DEFAULT_LEASE_TTL_SECONDS,
	now_ts: int = -1
) -> Dictionary:
	if _persistence == null or not _persistence.is_ready():
		return {"ok": false, "error": "Gateway persistence is not ready."}

	var clean_ticket := raw_ticket.strip_edges()
	if clean_ticket.is_empty():
		return {"ok": false, "code": "ERR_INVALID_TICKET", "error": "Join ticket is required."}

	var ticket_hash := clean_ticket.sha256_text()
	var clean_shard := shard_id.strip_edges()
	var clean_city := city_id.strip_edges()
	var ts := now_ts if now_ts >= 0 else int(Time.get_unix_time_from_system())
	var lease_expires_at := ts + maxi(10, lease_ttl_seconds)
	var expired_box := {"lease_id": ""}

	var res := _persistence.execute_write("claim_join_ticket", func(store: SQLiteGatewayStore) -> Dictionary:
		var rows := store.query_rows(
			"SELECT character_id, account_id, lease_id, shard_id, city_id, state, expires_at FROM session_leases WHERE join_ticket_hash = ?;",
			[ticket_hash]
		)
		if rows.is_empty():
			return {"ok": false, "code": "ERR_INVALID_TICKET", "error": "Join ticket not found or already consumed."}

		var lease: Dictionary = rows[0]
		if int(lease["expires_at"]) <= ts:
			expired_box["lease_id"] = String(lease["lease_id"])
			return {"ok": false, "code": "ERR_TICKET_EXPIRED", "error": "Join ticket expired."}

		var st := String(lease["state"])
		if st != "pending_claim" and st != "transferring":
			return {"ok": false, "code": "ERR_INVALID_TICKET_STATE", "error": "Ticket state '%s' cannot be claimed." % st}

		if String(lease["shard_id"]) != clean_shard or String(lease["city_id"]) != clean_city:
			return {
				"ok": false,
				"code": "ERR_DESTINATION_MISMATCH",
				"error": "Ticket is scoped to %s/%s, not %s/%s." % [
					String(lease["shard_id"]), String(lease["city_id"]), clean_shard, clean_city
				]
			}

		var lease_id := String(lease["lease_id"])
		var char_id := int(lease["character_id"])
		var was_transfer := (st == "transferring")
		if was_transfer:
			var upd_city := store.execute(
				"UPDATE characters SET current_city_id = ?, updated_at = ? WHERE id = ?;",
				[clean_city, ts, char_id]
			)
			if not upd_city:
				return {"ok": false, "error": store.get_last_error()}
		var upd_ok := store.execute(
			"UPDATE session_leases SET join_ticket_hash = '', state = 'active', heartbeat_at = ?, expires_at = ? WHERE lease_id = ?;",
			[ts, lease_expires_at, lease_id]
		)
		if not upd_ok:
			return {"ok": false, "error": store.get_last_error()}

		var snap := GatewayCharacterService.get_character_snapshot_in_tx(store, char_id)
		if not snap.get("ok", false):
			return snap

		return {
			"ok": true,
			"lease_id": lease_id,
			"account_id": int(lease["account_id"]),
			"character_id": char_id,
			"shard_id": clean_shard,
			"city_id": clean_city,
			"was_transfer": was_transfer,
			"expires_at": lease_expires_at,
			"character": snap["character"]
		}
	)
	if not String(expired_box["lease_id"]).is_empty():
		_purge_lease_by_id(String(expired_box["lease_id"]))
	return res


func _purge_lease_by_id(lease_id: String) -> void:
	_persistence.execute_write("purge_expired_lease", func(store: SQLiteGatewayStore) -> Dictionary:
		var ok := store.execute("DELETE FROM session_leases WHERE lease_id = ?;", [lease_id])
		return {"ok": ok, "error": store.get_last_error()}
	)


func renew_heartbeat(
	lease_id: String,
	shard_id: String,
	city_id: String,
	lease_ttl_seconds: int = DEFAULT_LEASE_TTL_SECONDS,
	now_ts: int = -1
) -> Dictionary:
	if _persistence == null or not _persistence.is_ready():
		return {"ok": false, "error": "Gateway persistence is not ready."}

	var clean_lease := lease_id.strip_edges()
	var clean_shard := shard_id.strip_edges()
	var clean_city := city_id.strip_edges()
	var ts := now_ts if now_ts >= 0 else int(Time.get_unix_time_from_system())
	var new_expiry := ts + maxi(10, lease_ttl_seconds)
	var expired_box := {"lease_id": ""}

	var res := _persistence.execute_write("renew_heartbeat", func(store: SQLiteGatewayStore) -> Dictionary:
		var rows := store.query_rows(
			"SELECT shard_id, city_id, state, expires_at FROM session_leases WHERE lease_id = ?;",
			[clean_lease]
		)
		if rows.is_empty():
			return {"ok": false, "code": "ERR_INVALID_LEASE", "error": "Session lease not found."}

		var lease: Dictionary = rows[0]
		if String(lease["state"]) != "active":
			return {"ok": false, "code": "ERR_LEASE_NOT_ACTIVE", "error": "Session lease is not active."}
		if String(lease["shard_id"]) != clean_shard or String(lease["city_id"]) != clean_city:
			return {"ok": false, "code": "ERR_DESTINATION_MISMATCH", "error": "Lease shard/city mismatch."}
		if int(lease["expires_at"]) <= ts:
			expired_box["lease_id"] = clean_lease
			return {"ok": false, "code": "ERR_LEASE_EXPIRED", "error": "Session lease expired."}

		if not store.execute(
			"UPDATE session_leases SET heartbeat_at = ?, expires_at = ? WHERE lease_id = ?;",
			[ts, new_expiry, clean_lease]
		):
			return {"ok": false, "error": store.get_last_error()}

		return {"ok": true, "lease_id": clean_lease, "expires_at": new_expiry}
	)
	if not String(expired_box["lease_id"]).is_empty():
		_purge_lease_by_id(String(expired_box["lease_id"]))
	return res


func begin_intra_shard_city_transfer(
	character_id: int,
	lease_id: String,
	from_city_id: String,
	to_city_id: String,
	checkpoint_patch: Dictionary = {},
	ttl_seconds: int = DEFAULT_TICKET_TTL_SECONDS,
	now_ts: int = -1,
	request_id: String = "",
	expected_shard_id: String = ""
) -> Dictionary:
	if _persistence == null or not _persistence.is_ready():
		return {"ok": false, "error": "Gateway persistence is not ready."}

	var clean_from := from_city_id.strip_edges()
	var clean_to := to_city_id.strip_edges()
	var clean_shard := expected_shard_id.strip_edges()
	if not WorldTopology.is_valid_city_id(clean_from) or not WorldTopology.is_valid_city_id(clean_to):
		return {"ok": false, "code": "ERR_INVALID_CITY", "error": "Invalid source or destination city."}
	if clean_from == clean_to:
		return {"ok": false, "code": "ERR_SAME_CITY", "error": "Source and destination city must differ."}
	if not clean_shard.is_empty() and not WorldTopology.is_valid_shard_id(clean_shard):
		return {"ok": false, "code": "ERR_INVALID_SHARD", "error": "Invalid official shard_id '%s'." % clean_shard}

	var clean_lease := lease_id.strip_edges()
	var ts := now_ts if now_ts >= 0 else int(Time.get_unix_time_from_system())
	var ticket_expiry := ts + maxi(5, ttl_seconds)
	var raw_ticket := _generate_token()
	var ticket_hash := raw_ticket.sha256_text()
	var expired_box := {"lease_id": ""}

	var res := _persistence.execute_write("begin_intra_shard_city_transfer", func(store: SQLiteGatewayStore) -> Dictionary:
		var rows := store.query_rows(
			"SELECT shard_id, city_id, state, expires_at FROM session_leases WHERE character_id = ? AND lease_id = ?;",
			[character_id, clean_lease]
		)
		if rows.is_empty():
			return {"ok": false, "code": "ERR_INVALID_LEASE", "error": "Session lease not found."}

		var lease: Dictionary = rows[0]
		var shard_id := String(lease["shard_id"])
		if not clean_shard.is_empty() and shard_id != clean_shard:
			return {"ok": false, "code": "ERR_SHARD_MISMATCH", "error": "Lease shard '%s' does not match '%s'." % [shard_id, clean_shard]}
		if String(lease["state"]) != "active":
			return {"ok": false, "code": "ERR_LEASE_NOT_ACTIVE", "error": "Only active leases can initiate city transfer."}
		if String(lease["city_id"]) != clean_from:
			return {"ok": false, "code": "ERR_CITY_MISMATCH", "error": "Lease is in '%s', not '%s'." % [String(lease["city_id"]), clean_from]}
		if int(lease["expires_at"]) <= ts:
			expired_box["lease_id"] = clean_lease
			return {"ok": false, "code": "ERR_LEASE_EXPIRED", "error": "Session lease expired."}

		var char_rows := store.query_rows(
			"SELECT shard_id, current_city_id FROM characters WHERE id = ?;",
			[character_id]
		)
		if char_rows.is_empty():
			return {"ok": false, "code": "ERR_CHARACTER_NOT_FOUND", "error": "Character not found."}
		var ch: Dictionary = char_rows[0]
		if String(ch["shard_id"]) != shard_id:
			return {"ok": false, "code": "ERR_SHARD_MISMATCH", "error": "Character shard mismatch during transfer."}
		if String(ch["current_city_id"]) != clean_from:
			return {"ok": false, "code": "ERR_CITY_MISMATCH", "error": "Character is persisted in '%s', not '%s'." % [String(ch["current_city_id"]), clean_from]}

		if _city_registry != null and not _city_registry.is_city_available(shard_id, clean_to, ts):
			return {
				"ok": false,
				"code": "ERR_CITY_UNAVAILABLE",
				"error": "Destination city node %s/%s is currently unavailable." % [shard_id, clean_to]
			}
		if not checkpoint_patch.is_empty():
			var cp_res := GatewayCharacterService.apply_checkpoint_in_tx(
				store, character_id, shard_id, clean_from, checkpoint_patch, ts, request_id
			)
			if not cp_res.get("ok", false):
				return cp_res

		# Keep characters.current_city_id at clean_from until destination claims the transfer ticket,
		# preventing a failed/expired handoff from stranding the character in an unvisited city.
		if not store.execute(
			"""UPDATE session_leases
			SET city_id = ?, join_ticket_hash = ?, state = 'transferring', heartbeat_at = ?, expires_at = ?
			WHERE lease_id = ?;""",
			[clean_to, ticket_hash, ts, ticket_expiry, clean_lease]
		):
			return {"ok": false, "error": store.get_last_error()}

		return {
			"ok": true,
			"shard_id": shard_id,
			"from_city_id": clean_from,
			"to_city_id": clean_to,
			"lease_id": clean_lease,
			"join_ticket": raw_ticket,
			"transfer_ticket": raw_ticket,
			"expires_at": ticket_expiry
		}
	, request_id)
	if not String(expired_box["lease_id"]).is_empty():
		_purge_lease_by_id(String(expired_box["lease_id"]))
	return res


func abort_intra_shard_city_transfer(
	character_id: int,
	lease_id: String,
	from_city_id: String,
	expected_shard_id: String = "",
	now_ts: int = -1,
	lease_ttl_seconds: int = DEFAULT_LEASE_TTL_SECONDS
) -> Dictionary:
	if _persistence == null or not _persistence.is_ready():
		return {"ok": false, "error": "Gateway persistence is not ready."}

	var clean_lease := lease_id.strip_edges()
	var clean_from := from_city_id.strip_edges()
	var clean_shard := expected_shard_id.strip_edges()
	if not WorldTopology.is_valid_city_id(clean_from):
		return {"ok": false, "code": "ERR_INVALID_CITY", "error": "Invalid source city_id for transfer abort."}

	var ts := now_ts if now_ts >= 0 else int(Time.get_unix_time_from_system())
	var restored_expiry := ts + maxi(10, lease_ttl_seconds)
	var expired_box := {"lease_id": ""}

	var res := _persistence.execute_write("abort_intra_shard_city_transfer", func(store: SQLiteGatewayStore) -> Dictionary:
		var rows := store.query_rows(
			"SELECT account_id, shard_id, city_id, state, expires_at FROM session_leases WHERE character_id = ? AND lease_id = ?;",
			[character_id, clean_lease]
		)
		if rows.is_empty():
			return {"ok": false, "code": "ERR_INVALID_LEASE", "error": "Session lease not found."}

		var lease: Dictionary = rows[0]
		var shard_id := String(lease["shard_id"])
		if not clean_shard.is_empty() and shard_id != clean_shard:
			return {"ok": false, "code": "ERR_SHARD_MISMATCH", "error": "Abort lease shard mismatch."}

		var st := String(lease["state"])
		if st == "active":
			if String(lease["city_id"]) != clean_from:
				return {"ok": false, "code": "ERR_TRANSFER_ALREADY_COMPLETED", "error": "Destination city already completed the transfer."}
			var already_snap := GatewayCharacterService.get_character_snapshot_in_tx(store, character_id)
			if not already_snap.get("ok", false):
				return already_snap
			return {
				"ok": true,
				"already_restored": true,
				"lease_id": clean_lease,
				"account_id": int(lease["account_id"]),
				"character_id": character_id,
				"shard_id": shard_id,
				"city_id": clean_from,
				"expires_at": int(lease["expires_at"]),
				"character": already_snap["character"]
			}

		if st != "transferring":
			return {"ok": false, "code": "ERR_INVALID_TRANSFER_STATE", "error": "Lease state '%s' cannot abort transfer." % st}

		if int(lease["expires_at"]) <= ts:
			expired_box["lease_id"] = clean_lease
			return {"ok": false, "code": "ERR_LEASE_EXPIRED", "error": "Transfer authorization already expired."}

		var char_rows := store.query_rows("SELECT current_city_id FROM characters WHERE id = ?;", [character_id])
		if char_rows.is_empty():
			return {"ok": false, "code": "ERR_CHARACTER_NOT_FOUND", "error": "Character not found."}
		if String(char_rows[0]["current_city_id"]) != clean_from:
			return {"ok": false, "code": "ERR_TRANSFER_ALREADY_COMPLETED", "error": "Character ownership already moved to destination."}

		if not store.execute(
			"""UPDATE session_leases
			SET city_id = ?, join_ticket_hash = '', state = 'active', heartbeat_at = ?, expires_at = ?
			WHERE lease_id = ?;""",
			[clean_from, ts, restored_expiry, clean_lease]
		):
			return {"ok": false, "error": store.get_last_error()}

		var snap := GatewayCharacterService.get_character_snapshot_in_tx(store, character_id)
		if not snap.get("ok", false):
			return snap

		return {
			"ok": true,
			"restored": true,
			"lease_id": clean_lease,
			"account_id": int(lease["account_id"]),
			"character_id": character_id,
			"shard_id": shard_id,
			"city_id": clean_from,
			"expires_at": restored_expiry,
			"character": snap["character"]
		}
	)
	if not String(expired_box["lease_id"]).is_empty():
		_purge_lease_by_id(String(expired_box["lease_id"]))
	return res


func recover_stranded_transfer(account_id: int, character_id: int, now_ts: int = -1) -> Dictionary:
	if _persistence == null or not _persistence.is_ready():
		return {"ok": false, "error": "Gateway persistence is not ready."}

	var ts := now_ts if now_ts >= 0 else int(Time.get_unix_time_from_system())
	return _persistence.execute_write("recover_stranded_transfer", func(store: SQLiteGatewayStore) -> Dictionary:
		var char_rows := store.query_rows(
			"SELECT id, account_id, shard_id, current_city_id FROM characters WHERE id = ?;",
			[character_id]
		)
		if char_rows.is_empty():
			return {"ok": false, "code": "ERR_CHARACTER_NOT_FOUND", "error": "Character not found."}
		var ch: Dictionary = char_rows[0]
		if int(ch["account_id"]) != account_id:
			return {"ok": false, "code": "ERR_CHARACTER_OWNERSHIP", "error": "Character does not belong to account."}

		var rows := store.query_rows(
			"SELECT lease_id, shard_id, city_id, state, expires_at FROM session_leases WHERE character_id = ?;",
			[character_id]
		)
		if rows.is_empty():
			return {
				"ok": true,
				"recovered": false,
				"already_clear": true,
				"character_id": character_id,
				"shard_id": String(ch["shard_id"]),
				"current_city_id": String(ch["current_city_id"])
			}

		var lease: Dictionary = rows[0]
		var st := String(lease["state"])
		if st != "transferring":
			return {"ok": false, "code": "ERR_TRANSFER_NOT_PENDING", "error": "Character lease state is '%s', not transferring." % st}

		var dest_shard := String(lease["shard_id"])
		var dest_city := String(lease["city_id"])
		var is_expired := int(lease["expires_at"]) <= ts
		var dest_online := (_city_registry != null and _city_registry.is_city_available(dest_shard, dest_city, ts))
		if not is_expired and dest_online:
			return {
				"ok": false,
				"code": "ERR_TRANSFER_IN_PROGRESS",
				"error": "Transfer to %s/%s is still active while destination is ONLINE." % [dest_shard, dest_city]
			}

		if not store.execute("DELETE FROM session_leases WHERE character_id = ?;", [character_id]):
			return {"ok": false, "error": store.get_last_error()}

		return {
			"ok": true,
			"recovered": true,
			"character_id": character_id,
			"shard_id": String(ch["shard_id"]),
			"current_city_id": String(ch["current_city_id"])
		}
	)


func release_lease(
	character_id: int,
	lease_id: String,
	checkpoint_patch: Dictionary = {},
	now_ts: int = -1,
	request_id: String = "",
	expected_shard_id: String = "",
	expected_city_id: String = ""
) -> Dictionary:
	if _persistence == null or not _persistence.is_ready():
		return {"ok": false, "error": "Gateway persistence is not ready."}

	var clean_lease := lease_id.strip_edges()
	var clean_shard := expected_shard_id.strip_edges()
	var clean_city := expected_city_id.strip_edges()
	var ts := now_ts if now_ts >= 0 else int(Time.get_unix_time_from_system())

	return _persistence.execute_write("release_lease", func(store: SQLiteGatewayStore) -> Dictionary:
		var rows := store.query_rows(
			"SELECT shard_id, city_id, state FROM session_leases WHERE character_id = ? AND lease_id = ?;",
			[character_id, clean_lease]
		)
		if rows.is_empty():
			return {"ok": false, "code": "ERR_INVALID_LEASE", "error": "Session lease not found."}

		var lease: Dictionary = rows[0]
		if not clean_shard.is_empty() and String(lease["shard_id"]) != clean_shard:
			return {"ok": false, "code": "ERR_DESTINATION_MISMATCH", "error": "Lease does not belong to shard '%s'." % clean_shard}
		if not clean_city.is_empty() and String(lease["city_id"]) != clean_city:
			return {"ok": false, "code": "ERR_DESTINATION_MISMATCH", "error": "Lease does not belong to city '%s'." % clean_city}
		if not checkpoint_patch.is_empty() and String(lease["state"]) == "active":
			var cp_res := GatewayCharacterService.apply_checkpoint_in_tx(
				store,
				character_id,
				String(lease["shard_id"]),
				String(lease["city_id"]),
				checkpoint_patch,
				ts,
				request_id
			)
			if not cp_res.get("ok", false):
				return cp_res

		if not store.execute("DELETE FROM session_leases WHERE lease_id = ?;", [clean_lease]):
			return {"ok": false, "error": store.get_last_error()}

		return {"ok": true, "character_id": character_id, "released": true}
	, request_id)


func sweep_expired_leases(now_ts: int = -1) -> Dictionary:
	if _persistence == null or not _persistence.is_ready():
		return {"ok": false, "error": "Gateway persistence is not ready."}
	return _persistence.recover_stale_sessions(now_ts, false)


func clear_orphaned_city_leases(shard_id: String, city_id: String) -> Dictionary:
	## Clears active leases owned by a crashed OS city process once a new instance replaces it.
	if _persistence == null or not _persistence.is_ready():
		return {"ok": false, "error": "Gateway persistence is not ready."}
	var clean_shard := shard_id.strip_edges()
	var clean_city := city_id.strip_edges()
	return _persistence.execute_write("clear_orphaned_city_leases", func(store: SQLiteGatewayStore) -> Dictionary:
		var cnt_rows := store.query_rows(
			"SELECT COUNT(*) AS cnt FROM session_leases WHERE shard_id = ? AND city_id = ? AND state = 'active';",
			[clean_shard, clean_city]
		)
		var cleared := int(cnt_rows[0]["cnt"]) if not cnt_rows.is_empty() else 0
		if not store.execute(
			"DELETE FROM session_leases WHERE shard_id = ? AND city_id = ? AND state = 'active';",
			[clean_shard, clean_city]
		):
			return {"ok": false, "error": store.get_last_error()}
		return {"ok": true, "cleared_leases": cleared}
	)


func get_shard_population(shard_id: String, now_ts: int = -1) -> Dictionary:
	if _persistence == null or not _persistence.is_ready():
		return {"ok": false, "error": "Gateway persistence is not ready."}
	var ts := now_ts if now_ts >= 0 else int(Time.get_unix_time_from_system())
	var q := _persistence.query_rows(
		"SELECT COUNT(*) AS cnt FROM session_leases WHERE shard_id = ? AND expires_at > ?;",
		[shard_id.strip_edges(), ts]
	)
	if not q.get("ok", false):
		return q
	var rows: Array = q["rows"]
	var cnt := int(rows[0]["cnt"]) if not rows.is_empty() else 0
	return {"ok": true, "shard_id": shard_id, "active_count": cnt}
