class_name CitySpawnSessionManager
extends RefCounted
## City-side authoritative spawn preparation, character-state validation, and client entry server.
## Shared across Oakland (Checkpoint 5) and Chicago (Checkpoint 6); holds zero SQLite dependencies.

var _controller: CityNodeController = null
var _tcp_server: TCPServer = null
var _peers: Array[Dictionary] = []
var _next_peer_seq: int = 0
var _active_players: Dictionary = {} # character_id (int) -> Dictionary
var _peer_to_character: Dictionary = {} # peer_id (String) -> int
var _pending_state_patches: Dictionary = {} # character_id (int) -> Dictionary
var _pending_outgoing_transfers: Dictionary = {} # character_id (int) -> Dictionary
var _in_flight_transfers: Dictionary = {} # character_id (int) -> bool
var _char_to_entity: Dictionary = {} # character_id (int) -> opaque runtime entity_id (int)
var _entity_to_char: Dictionary = {} # opaque runtime entity_id (int) -> character_id (int)
var _pending_sim_tokens: Dictionary = {} # sha256(sim_token) -> Dictionary
var _evicted_tcp_peers: Dictionary = {} # tcp_peer_id (String) -> true
var _sim_session_revoked_cb: Callable = Callable()
var _sim_session_bound_cb: Callable = Callable()
var _sim_session_udp_drop_cb: Callable = Callable()
var _last_error: String = ""
var _post_claim_test_hook: Callable = Callable()


func _init(controller: CityNodeController) -> void:
	_controller = controller


func get_last_error() -> String:
	return _last_error


func set_post_claim_test_hook(hook: Callable) -> void:
	## Optional test hook invoked after Gateway claim to simulate malformed state or mid-entry failures.
	_post_claim_test_hook = hook


func set_sim_callbacks(
	on_revoked: Callable = Callable(),
	on_bound: Callable = Callable(),
	on_udp_dropped: Callable = Callable()
) -> void:
	_sim_session_revoked_cb = on_revoked
	_sim_session_bound_cb = on_bound
	_sim_session_udp_drop_cb = on_udp_dropped


func get_entity_id_for_character(character_id: int) -> int:
	return int(_char_to_entity.get(character_id, 0))


func get_character_id_for_entity(entity_id: int) -> int:
	return int(_entity_to_char.get(entity_id, 0))


func get_active_character_ids() -> Array[int]:
	var out: Array[int] = []
	for k: Variant in _active_players.keys():
		out.append(int(k))
	return out


func update_character_lease_expiry(character_id: int, new_expires_at: int) -> void:
	if _active_players.has(character_id):
		(_active_players[character_id] as Dictionary)["expires_at"] = new_expires_at


func _revoke_pending_tokens_for_char(character_id: int) -> void:
	for token_hash_var: Variant in _pending_sim_tokens.keys().duplicate():
		var token_hash := String(token_hash_var)
		var entry: Dictionary = _pending_sim_tokens[token_hash]
		if int(entry.get("character_id", 0)) == character_id:
			_pending_sim_tokens.erase(token_hash)


func _issue_sim_token_for_record(rec: Dictionary, now_ts: int = -1) -> Dictionary:
	var ts := now_ts if now_ts >= 0 else int(Time.get_unix_time_from_system())
	var char_id := int(rec.get("character_id", 0))
	var entity_id := int(rec.get("entity_id", 0))
	var lease_expires_at := int(rec.get("expires_at", 0))
	if char_id <= 0 or entity_id <= 0:
		return {"ok": false, "code": "ERR_INVALID_STATE", "error": "Missing runtime entity mapping."}
	if lease_expires_at <= ts:
		return {"ok": false, "code": "ERR_LEASE_EXPIRED", "error": "Gateway session lease expired."}

	_revoke_pending_tokens_for_char(char_id)
	var token_expires_at := mini(ts + SimProtocol.SIM_TOKEN_TTL_SEC, lease_expires_at)
	if token_expires_at <= ts:
		return {"ok": false, "code": "ERR_LEASE_EXPIRED", "error": "Insufficient lease validity for sim token."}

	var raw_token := SimProtocol.generate_sim_token()
	var token_hash := SimProtocol.hash_sim_token(raw_token)
	_pending_sim_tokens[token_hash] = {
		"character_id": char_id,
		"entity_id": entity_id,
		"account_id": int(rec.get("account_id", 0)),
		"lease_id": String(rec.get("lease_id", "")),
		"tcp_peer_id": String(rec.get("peer_id", "")),
		"expires_at": token_expires_at,
		"lease_expires_at": lease_expires_at
	}

	var resolved_sim_port := _controller.sim_listen_port if _controller.sim_listen_port > 0 else CityConfig.derive_sim_port(_controller.listen_port)
	return {
		"ok": true,
		"sim_session": {
			"sim_host": _controller.listen_host,
			"sim_udp_port": resolved_sim_port,
			"sim_token": raw_token,
			"sim_token_expires_at": token_expires_at,
			"entity_id": entity_id,
			"server_tick_hz": SimProtocol.SIM_TICK_HZ
		}
	}


func start_client_listener(host: String = "", port: int = -1) -> Dictionary:
	_last_error = ""
	stop_client_listener()
	if _controller == null:
		_last_error = "CityNodeController is required."
		return {"ok": false, "code": "ERR_INVALID_STATE", "error": _last_error}

	var bind_host := host.strip_edges() if not host.strip_edges().is_empty() else _controller.listen_host
	var bind_port := port if port > 0 else _controller.listen_port
	if bind_port < 1 or bind_port > 65535:
		_last_error = "Invalid client listen port: %d" % bind_port
		return {"ok": false, "code": "ERR_INVALID_PORT", "error": _last_error}

	var srv := TCPServer.new()
	var err := srv.listen(bind_port, bind_host)
	if err != OK:
		_last_error = "Failed binding city client TCP listener on %s:%d (err=%d)." % [bind_host, bind_port, err]
		return {"ok": false, "code": "ERR_LISTEN_FAILED", "error": _last_error}

	_tcp_server = srv
	return {"ok": true, "listen_host": bind_host, "listen_port": bind_port}


func stop_client_listener() -> void:
	for entry: Dictionary in _peers:
		var peer := entry.get("peer") as StreamPeerTCP
		if peer != null:
			peer.disconnect_from_host()
	_peers.clear()
	if _tcp_server != null:
		_tcp_server.stop()
		_tcp_server = null


func is_listening() -> bool:
	return _tcp_server != null and _tcp_server.is_listening()


func get_active_player_count() -> int:
	return _active_players.size()


func has_active_player(character_id: int) -> bool:
	return _active_players.has(character_id)


func get_active_player_record(character_id: int) -> Dictionary:
	if not _active_players.has(character_id):
		return {}
	return (_active_players[character_id] as Dictionary).duplicate(true)


func set_active_player_position(character_id: int, position: Vector3) -> Dictionary:
	if not _active_players.has(character_id):
		return {"ok": false, "code": "ERR_CHARACTER_NOT_SPAWNED", "error": "Character %d is not spawned in city." % character_id}
	var rec: Dictionary = _active_players[character_id]
	rec["last_position"] = position
	return {"ok": true}


func stage_authoritative_state_patch(character_id: int, patch: Dictionary) -> Dictionary:
	if not _active_players.has(character_id):
		return {"ok": false, "code": "ERR_CHARACTER_NOT_SPAWNED", "error": "Character %d is not spawned in city." % character_id}
	var cur: Dictionary = (_pending_state_patches.get(character_id, {}) as Dictionary).duplicate(true)
	for k_var: Variant in patch.keys():
		var k := String(k_var)
		if k == "delta_cash_cents" or k == "delta_bank_cents":
			cur[k] = int(cur.get(k, 0)) + int(patch[k])
		else:
			cur[k] = patch[k]
	if patch.has("pos_x") or patch.has("pos_y") or patch.has("pos_z"):
		var rec: Dictionary = _active_players[character_id]
		var prev_pos: Vector3 = rec.get("last_position", CitySpawnContract.get_default_spawn_position(_controller.city_id))
		rec["last_position"] = Vector3(
			float(patch.get("pos_x", prev_pos.x)),
			float(patch.get("pos_y", prev_pos.y)),
			float(patch.get("pos_z", prev_pos.z))
		)
	_pending_state_patches[character_id] = cur
	return {"ok": true}


func prepare_spawn_from_claim(claim_data: Dictionary, client_peer_id: String = "direct") -> Dictionary:
	if _controller == null or not _controller.is_registered():
		return {"ok": false, "code": "ERR_CITY_NOT_READY", "error": "City node is not registered and ONLINE."}

	var claimed_lease := String(claim_data.get("lease_id", "")).strip_edges()
	var claimed_account_id := int(claim_data.get("account_id", 0))
	var claimed_char_id := int(claim_data.get("character_id", 0))
	var claimed_shard := String(claim_data.get("shard_id", "")).strip_edges()
	var claimed_city := String(claim_data.get("city_id", "")).strip_edges()
	var expires_at := int(claim_data.get("expires_at", 0))

	if claimed_lease.is_empty() or claimed_account_id <= 0 or claimed_char_id <= 0:
		return {"ok": false, "code": "ERR_MALFORMED_CHARACTER_STATE", "error": "Gateway claim missing lease or identity fields."}
	if claimed_shard != _controller.shard_id:
		return {"ok": false, "code": "ERR_SHARD_MISMATCH", "error": "Claim shard '%s' does not match city shard '%s'." % [claimed_shard, _controller.shard_id]}
	if claimed_city != _controller.city_id:
		return {"ok": false, "code": "ERR_CITY_MISMATCH", "error": "Claim city '%s' does not match '%s'." % [claimed_city, _controller.city_id]}

	var char_var: Variant = claim_data.get("character", null)
	if typeof(char_var) != TYPE_DICTIONARY:
		return {"ok": false, "code": "ERR_MALFORMED_CHARACTER_STATE", "error": "Gateway claim missing authoritative character snapshot."}
	var char_snap: Dictionary = char_var as Dictionary

	if int(char_snap.get("id", 0)) != claimed_char_id:
		return {"ok": false, "code": "ERR_MALFORMED_CHARACTER_STATE", "error": "Character snapshot ID does not match claimed character_id."}
	if int(char_snap.get("account_id", 0)) != claimed_account_id:
		return {"ok": false, "code": "ERR_MALFORMED_CHARACTER_STATE", "error": "Character snapshot account_id does not match claimed account_id."}

	if _active_players.has(claimed_char_id):
		return {"ok": false, "code": "ERR_DUPLICATE_SPAWN", "error": "Character %d is already spawned in %s/%s." % [claimed_char_id, _controller.shard_id, _controller.city_id]}

	var handoff_res := CitySpawnContract.build_spawn_handoff(
		char_snap,
		_controller.shard_id,
		_controller.city_id,
		claimed_lease
	)
	if not handoff_res.get("ok", false):
		return handoff_res

	var handoff: Dictionary = handoff_res["spawn"]
	var valid_handoff := CitySpawnContract.validate_spawn_handoff(handoff)
	if not valid_handoff.get("ok", false):
		return valid_handoff

	var client_spawn := CitySpawnContract.to_client_spawn_payload(handoff, expires_at)
	var structured_handoff := CitySpawnContract.to_structured_handoff(handoff, expires_at)
	var entity_id := SimProtocol.allocate_opaque_entity_id(_entity_to_char, claimed_char_id)
	var now_ts := int(Time.get_unix_time_from_system())

	var record := {
		"character_id": claimed_char_id,
		"account_id": claimed_account_id,
		"lease_id": claimed_lease,
		"entity_id": entity_id,
		"peer_id": client_peer_id,
		"enet_peer_id": -1,
		"sim_state": "PENDING_BIND",
		"sim_issued_at": now_ts,
		"udp_dropped_at": 0,
		"expires_at": expires_at,
		"handoff": handoff,
		"structured_handoff": structured_handoff,
		"client_spawn": client_spawn,
		"last_position": CitySpawnContract.extract_spawn_vector(handoff)
	}
	_active_players[claimed_char_id] = record
	_char_to_entity[claimed_char_id] = entity_id
	_entity_to_char[entity_id] = claimed_char_id
	if not client_peer_id.is_empty():
		_peer_to_character[client_peer_id] = claimed_char_id

	var sim_tok_res := _issue_sim_token_for_record(record, now_ts)
	if not sim_tok_res.get("ok", false):
		_active_players.erase(claimed_char_id)
		_char_to_entity.erase(claimed_char_id)
		_entity_to_char.erase(entity_id)
		if not client_peer_id.is_empty():
			_peer_to_character.erase(client_peer_id)
		return sim_tok_res

	return {
		"ok": true,
		"character_id": claimed_char_id,
		"entity_id": entity_id,
		"client_spawn": client_spawn,
		"sim_session": sim_tok_res["sim_session"],
		"server_handoff": handoff,
		"structured_handoff": structured_handoff
	}


func enter_with_ticket(client_peer_id: String, enter_request: Dictionary) -> Dictionary:
	if _controller == null or not _controller.is_registered():
		return {"ok": false, "code": "ERR_CITY_NOT_READY", "error": "City node is not ready."}

	var req_check := CityEntryProtocol.validate_client_request(enter_request)
	if not req_check.get("ok", false):
		return req_check
	if String(enter_request.get("message_type", "")) != CityEntryProtocol.MSG_CITY_ENTER:
		return {"ok": false, "code": "ERR_INVALID_REQUEST", "error": "Expected city_enter request."}

	if not client_peer_id.is_empty() and _peer_to_character.has(client_peer_id):
		return {"ok": false, "code": "ERR_DUPLICATE_SPAWN", "error": "Client peer already holds an active spawned character."}

	var payload: Dictionary = enter_request["payload"]
	var join_ticket := String(payload["join_ticket"]).strip_edges()

	var claim_resp := _controller.claim_player_ticket(join_ticket)
	if not claim_resp.get("ok", false):
		return {
			"ok": false,
			"code": String(claim_resp.get("code", "ERR_TICKET_CLAIM_FAILED")),
			"error": String(claim_resp.get("error", "Gateway rejected join ticket."))
		}

	var claim_data: Dictionary = (claim_resp["data"] as Dictionary).duplicate(true)
	if _post_claim_test_hook.is_valid():
		claim_data = _post_claim_test_hook.call(claim_data) as Dictionary

	var prep := prepare_spawn_from_claim(claim_data, client_peer_id)
	if not prep.get("ok", false):
		# Roll back Gateway session lease if spawn preparation failed after claiming the ticket.
		var rollback_char_id := int(claim_resp["data"].get("character_id", 0))
		var rollback_lease := String(claim_resp["data"].get("lease_id", ""))
		if rollback_char_id > 0 and not rollback_lease.is_empty():
			_controller.release_player_lease(rollback_char_id, rollback_lease)
		return prep

	return prep


func begin_character_transfer(client_peer_id: String, transfer_request: Dictionary) -> Dictionary:
	if _controller == null or not _controller.is_registered():
		return {"ok": false, "code": "ERR_CITY_NOT_READY", "error": "City node is not registered and ONLINE."}

	var req_check := CityEntryProtocol.validate_client_request(transfer_request)
	if not req_check.get("ok", false):
		return req_check
	if String(transfer_request.get("message_type", "")) != CityEntryProtocol.MSG_CITY_TRANSFER:
		return {"ok": false, "code": "ERR_INVALID_REQUEST", "error": "Expected city_transfer request."}

	var payload: Dictionary = transfer_request["payload"]
	var char_id := int(payload["character_id"])
	var to_city := String(payload["to_city_id"]).strip_edges()

	if _in_flight_transfers.has(char_id):
		return {"ok": false, "code": "ERR_TRANSFER_IN_PROGRESS", "error": "Transfer for character %d is already executing." % char_id}

	if _pending_outgoing_transfers.has(char_id):
		var pending_rec: Dictionary = _pending_outgoing_transfers[char_id]
		if client_peer_id.is_empty() or String(pending_rec.get("peer_id", "")) == client_peer_id:
			return {"ok": false, "code": "ERR_TRANSFER_IN_PROGRESS", "error": "Transfer for character %d is already in progress." % char_id}
		return {"ok": false, "code": "ERR_UNAUTHORIZED_TRANSFER", "error": "Peer does not own active character %d." % char_id}

	if not client_peer_id.is_empty() and int(_peer_to_character.get(client_peer_id, 0)) != char_id:
		return {"ok": false, "code": "ERR_UNAUTHORIZED_TRANSFER", "error": "Peer does not own active character %d." % char_id}

	if not _active_players.has(char_id):
		return {"ok": false, "code": "ERR_CHARACTER_NOT_SPAWNED", "error": "Character %d is not spawned in city." % char_id}

	if not WorldTopology.is_valid_city_id(to_city):
		return {"ok": false, "code": "ERR_INVALID_CITY", "error": "Unsupported destination city '%s'." % to_city}
	if to_city == _controller.city_id:
		return {"ok": false, "code": "ERR_SAME_CITY", "error": "Cannot transfer from '%s' to the same city." % to_city}

	var rec: Dictionary = _active_players[char_id]
	var lease_id := String(rec["lease_id"])
	var account_id := int(rec["account_id"])
	var pos: Vector3 = rec.get("last_position", CitySpawnContract.get_default_spawn_position(_controller.city_id))
	var staged: Dictionary = (_pending_state_patches.get(char_id, {}) as Dictionary).duplicate(true)
	var checkpoint_patch := CitySpawnContract.build_pose_checkpoint_patch(pos, staged)

	_in_flight_transfers[char_id] = true
	var gw_res := _controller.begin_player_transfer(
		char_id,
		lease_id,
		to_city,
		checkpoint_patch,
		String(transfer_request.get("request_id", ""))
	)
	_in_flight_transfers.erase(char_id)

	if not gw_res.get("ok", false):
		var err_code := String(gw_res.get("code", "ERR_TRANSFER_FAILED"))
		if err_code in ["ERR_INSUFFICIENT_CASH", "ERR_INSUFFICIENT_BANK", "ERR_INVALID_PATCH"]:
			_pending_state_patches.erase(char_id)
		return {
			"ok": false,
			"code": err_code,
			"error": String(gw_res.get("error", "Gateway rejected city transfer."))
		}

	# Remove source city session ownership immediately so source & destination never double-own the character.
	var old_entity_id := int(rec.get("entity_id", 0))
	var old_enet_peer := int(rec.get("enet_peer_id", -1))
	_revoke_pending_tokens_for_char(char_id)
	_char_to_entity.erase(char_id)
	if old_entity_id > 0:
		_entity_to_char.erase(old_entity_id)
	_active_players.erase(char_id)
	if not client_peer_id.is_empty() and _peer_to_character.get(client_peer_id, 0) == char_id:
		_peer_to_character.erase(client_peer_id)
	_pending_state_patches.erase(char_id)
	if _sim_session_revoked_cb.is_valid():
		_sim_session_revoked_cb.call(char_id, old_entity_id, old_enet_peer, "city_transfer")

	var xfer_data: Dictionary = gw_res["data"]
	var expires_at := int(xfer_data.get("expires_at", 0))
	if not client_peer_id.is_empty():
		_pending_outgoing_transfers[char_id] = {
			"peer_id": client_peer_id,
			"account_id": account_id,
			"lease_id": lease_id,
			"to_city_id": to_city,
			"expires_at": expires_at
		}

	return {
		"ok": true,
		"transfer": {
			"transfer_ticket": String(xfer_data["transfer_ticket"]),
			"character_id": char_id,
			"shard_id": String(xfer_data["shard_id"]),
			"from_city_id": String(xfer_data["from_city_id"]),
			"to_city_id": String(xfer_data["to_city_id"]),
			"destination_host": String(xfer_data["destination_host"]),
			"destination_port": int(xfer_data["destination_port"]),
			"expires_at": expires_at
		}
	}


func abort_character_transfer(client_peer_id: String, abort_request: Dictionary) -> Dictionary:
	if _controller == null or not _controller.is_registered():
		return {"ok": false, "code": "ERR_CITY_NOT_READY", "error": "City node is not registered and ONLINE."}

	var req_check := CityEntryProtocol.validate_client_request(abort_request)
	if not req_check.get("ok", false):
		return req_check
	if String(abort_request.get("message_type", "")) != CityEntryProtocol.MSG_CITY_ABORT_TRANSFER:
		return {"ok": false, "code": "ERR_INVALID_REQUEST", "error": "Expected city_abort_transfer request."}

	var char_id := int(abort_request["payload"]["character_id"])
	if not _pending_outgoing_transfers.has(char_id):
		return {"ok": false, "code": "ERR_NO_PENDING_TRANSFER", "error": "No pending outgoing transfer found for character %d." % char_id}

	var rec: Dictionary = _pending_outgoing_transfers[char_id]
	if not client_peer_id.is_empty() and String(rec.get("peer_id", "")) != client_peer_id:
		return {"ok": false, "code": "ERR_UNAUTHORIZED_TRANSFER", "error": "Peer does not own pending transfer for character %d." % char_id}

	var lease_id := String(rec["lease_id"])
	var ab_res := _controller.abort_player_transfer(
		char_id,
		lease_id,
		"destination_handoff_failed",
		String(abort_request.get("request_id", ""))
	)
	_pending_outgoing_transfers.erase(char_id)
	if not ab_res.get("ok", false):
		return {
			"ok": false,
			"code": String(ab_res.get("code", "ERR_TRANSFER_ABORT_FAILED")),
			"error": String(ab_res.get("error", "Gateway rejected transfer abort."))
		}

	var prep := prepare_spawn_from_claim(ab_res["data"] as Dictionary, client_peer_id)
	if not prep.get("ok", false):
		_controller.release_player_lease(char_id, lease_id)
		return prep

	return {
		"ok": true,
		"restored": true,
		"spawn": prep["client_spawn"],
		"sim_session": prep["sim_session"]
	}


func leave_character(character_id: int, commit_pose: bool = true) -> Dictionary:
	if not _active_players.has(character_id):
		return {"ok": false, "code": "ERR_CHARACTER_NOT_SPAWNED", "error": "Character %d is not spawned in city." % character_id}

	var rec: Dictionary = _active_players[character_id]
	var lease_id := String(rec["lease_id"])
	var peer_id := String(rec.get("peer_id", ""))
	var pos: Vector3 = rec.get("last_position", CitySpawnContract.get_default_spawn_position(_controller.city_id))
	var staged: Dictionary = (_pending_state_patches.get(character_id, {}) as Dictionary).duplicate(true)
	var patch := CitySpawnContract.build_pose_checkpoint_patch(pos, staged) if commit_pose else {}

	var entity_id := int(rec.get("entity_id", 0))
	var enet_peer := int(rec.get("enet_peer_id", -1))
	_revoke_pending_tokens_for_char(character_id)
	_char_to_entity.erase(character_id)
	if entity_id > 0:
		_entity_to_char.erase(entity_id)
	_active_players.erase(character_id)
	_pending_state_patches.erase(character_id)
	_pending_outgoing_transfers.erase(character_id)
	if not peer_id.is_empty() and _peer_to_character.get(peer_id, 0) == character_id:
		_peer_to_character.erase(peer_id)
	if _sim_session_revoked_cb.is_valid():
		_sim_session_revoked_cb.call(character_id, entity_id, enet_peer, "leave_character")

	if _controller != null and _controller.is_registered():
		return _controller.release_player_lease(character_id, lease_id, patch)
	return {"ok": true, "local_only": true}


func redeem_sim_token(raw_token: String, enet_peer_id: int, now_ts: int = -1) -> Dictionary:
	var clean_tok := raw_token.strip_edges()
	if clean_tok.is_empty() or enet_peer_id < 0:
		return {"ok": false, "code": "ERR_SIM_AUTH_INVALID", "error": "Missing sim_token or peer ID."}
	var token_hash := SimProtocol.hash_sim_token(clean_tok)
	if not _pending_sim_tokens.has(token_hash):
		return {"ok": false, "code": "ERR_SIM_AUTH_INVALID", "error": "sim_token invalid, expired, or already consumed."}

	var entry: Dictionary = _pending_sim_tokens[token_hash]
	_pending_sim_tokens.erase(token_hash) # Single-use bearer credential: consume immediately!

	var ts := now_ts if now_ts >= 0 else int(Time.get_unix_time_from_system())
	if int(entry.get("expires_at", 0)) <= ts:
		return {"ok": false, "code": "ERR_SIM_TOKEN_EXPIRED", "error": "sim_token expired."}

	var char_id := int(entry["character_id"])
	if not _active_players.has(char_id):
		return {"ok": false, "code": "ERR_SIM_SESSION_GONE", "error": "Character session is no longer active."}

	var rec: Dictionary = _active_players[char_id]
	if int(rec.get("expires_at", 0)) <= ts:
		return {"ok": false, "code": "ERR_LEASE_EXPIRED", "error": "Gateway session lease expired."}
	if int(rec.get("enet_peer_id", -1)) != -1:
		return {"ok": false, "code": "ERR_SIM_ALREADY_BOUND", "error": "Session already bound to an active ENet peer."}
	if String(rec.get("peer_id", "")) != String(entry.get("tcp_peer_id", "")):
		return {"ok": false, "code": "ERR_SIM_TCP_MISMATCH", "error": "Owning TCP control peer no longer matches."}

	rec["enet_peer_id"] = enet_peer_id
	rec["sim_state"] = "BOUND_ACTIVE"
	rec["udp_dropped_at"] = 0

	var handoff: Dictionary = rec.get("handoff", {})
	var entity_id := int(rec["entity_id"])
	if _sim_session_bound_cb.is_valid():
		_sim_session_bound_cb.call(
			char_id,
			entity_id,
			enet_peer_id,
			String(handoff.get("name", "Citizen")),
			rec.get("last_position", Vector3(0.0, 0.5, 0.0)),
			0.0
		)

	return {
		"ok": true,
		"entity_id": entity_id,
		"character_id": char_id,
		"name": String(handoff.get("name", "Citizen")),
		"pos": rec.get("last_position", Vector3(0.0, 0.5, 0.0))
	}


func mark_enet_disconnected(entity_id: int, now_ts: int = -1) -> Dictionary:
	var char_id := get_character_id_for_entity(entity_id)
	if char_id <= 0 or not _active_players.has(char_id):
		return {"ok": false, "code": "ERR_ENTITY_NOT_FOUND"}
	var ts := now_ts if now_ts >= 0 else int(Time.get_unix_time_from_system())
	var rec: Dictionary = _active_players[char_id]
	var old_peer := int(rec.get("enet_peer_id", -1))
	rec["enet_peer_id"] = -1
	rec["sim_state"] = "UDP_RECONNECTING"
	rec["udp_dropped_at"] = ts
	if _sim_session_udp_drop_cb.is_valid():
		_sim_session_udp_drop_cb.call(char_id, entity_id, old_peer)
	return {"ok": true, "character_id": char_id, "entity_id": entity_id}


func refresh_sim_token(client_peer_id: String, character_id: int, now_ts: int = -1) -> Dictionary:
	if _controller == null or not _controller.is_registered():
		return {"ok": false, "code": "ERR_CITY_NOT_READY", "error": "City node is not ready."}
	if not client_peer_id.is_empty() and int(_peer_to_character.get(client_peer_id, 0)) != character_id:
		return {"ok": false, "code": "ERR_UNAUTHORIZED_REFRESH", "error": "TCP peer does not own active character %d." % character_id}
	if not _active_players.has(character_id):
		return {"ok": false, "code": "ERR_CHARACTER_NOT_SPAWNED", "error": "Character %d is not spawned." % character_id}

	var ts := now_ts if now_ts >= 0 else int(Time.get_unix_time_from_system())
	var rec: Dictionary = _active_players[character_id]
	if String(rec.get("peer_id", "")) != client_peer_id:
		return {"ok": false, "code": "ERR_UNAUTHORIZED_REFRESH", "error": "TCP peer ownership mismatch."}

	var sim_state := String(rec.get("sim_state", ""))
	if sim_state == "UDP_RECONNECTING":
		var dropped_at := int(rec.get("udp_dropped_at", 0))
		if dropped_at <= 0 or ts - dropped_at > SimProtocol.UDP_RECONNECT_GRACE_SEC:
			return {"ok": false, "code": "ERR_UDP_GRACE_EXPIRED", "error": "ENet reconnection grace window elapsed."}
	elif sim_state == "BOUND_ACTIVE":
		return {"ok": false, "code": "ERR_SIM_ALREADY_BOUND", "error": "ENet peer is already active."}

	var tok_res := _issue_sim_token_for_record(rec, ts)
	if not tok_res.get("ok", false):
		return tok_res
	rec["sim_state"] = "PENDING_BIND"
	rec["sim_issued_at"] = ts
	return {"ok": true, "sim_session": tok_res["sim_session"]}


func sweep_sim_grace_timeouts(now_ts: int = -1) -> Array[int]:
	var ts := now_ts if now_ts >= 0 else int(Time.get_unix_time_from_system())
	for th_var: Variant in _pending_sim_tokens.keys().duplicate():
		var th := String(th_var)
		var entry: Dictionary = _pending_sim_tokens[th]
		if int(entry.get("expires_at", 0)) <= ts:
			_pending_sim_tokens.erase(th)

	var expired_chars: Array[int] = []
	for char_var: Variant in _active_players.keys().duplicate():
		var cid := int(char_var)
		var rec: Dictionary = _active_players[cid]
		var lease_exp := int(rec.get("expires_at", 0))
		var st := String(rec.get("sim_state", ""))
		var expired := (lease_exp > 0 and ts >= lease_exp)
		if not expired and st == "UDP_RECONNECTING":
			var dropped := int(rec.get("udp_dropped_at", 0))
			if dropped > 0 and ts - dropped > SimProtocol.UDP_RECONNECT_GRACE_SEC:
				expired = true
		elif not expired and st == "PENDING_BIND":
			var issued := int(rec.get("sim_issued_at", 0))
			if issued > 0 and ts - issued > SimProtocol.SIM_TOKEN_TTL_SEC:
				expired = true
		if expired:
			expired_chars.append(cid)

	for ec: int in expired_chars:
		var commit_pose := true
		var rec: Dictionary = _active_players.get(ec, {})
		if not rec.is_empty() and ts >= int(rec.get("expires_at", 0)):
			commit_pose = false # Gateway lease expired -> never write late checkpoint!
		leave_character(ec, commit_pose)

	return expired_chars


func _clear_pending_transfer_for_peer(peer_id: String) -> void:
	if peer_id.is_empty():
		return
	for char_var: Variant in _pending_outgoing_transfers.keys().duplicate():
		var char_id := int(char_var)
		var rec: Dictionary = _pending_outgoing_transfers[char_id]
		if String(rec.get("peer_id", "")) == peer_id:
			_pending_outgoing_transfers.erase(char_id)


func leave_by_peer(peer_id: String) -> void:
	_clear_pending_transfer_for_peer(peer_id)
	if not _peer_to_character.has(peer_id):
		return
	var char_id := int(_peer_to_character[peer_id])
	leave_character(char_id, true)


func schedule_tcp_disconnect(peer_id: String) -> void:
	if not peer_id.is_empty():
		_evicted_tcp_peers[peer_id] = true


func despawn_all_and_release(commit_pose: bool = true) -> void:
	var ids: Array = _active_players.keys().duplicate()
	for id_var: Variant in ids:
		var cid := int(id_var)
		if not commit_pose and _active_players.has(cid):
			var pid := String((_active_players[cid] as Dictionary).get("peer_id", ""))
			if not pid.is_empty():
				_evicted_tcp_peers[pid] = true
		leave_character(cid, commit_pose)
	_peer_to_character.clear()
	_pending_state_patches.clear()
	_pending_outgoing_transfers.clear()
	_in_flight_transfers.clear()
	_pending_sim_tokens.clear()
	_char_to_entity.clear()
	_entity_to_char.clear()


func poll_clients() -> int:
	if _tcp_server == null or not _tcp_server.is_listening():
		return 0

	while _tcp_server.is_connection_available():
		var client := _tcp_server.take_connection()
		if client != null:
			client.set_no_delay(true)
			_next_peer_seq += 1
			_peers.append({
				"peer_id": "city_peer_%d" % _next_peer_seq,
				"peer": client,
				"buffer": PackedByteArray()
			})

	var handled := 0
	var keep_peers: Array[Dictionary] = []
	for entry: Dictionary in _peers:
		var peer_id := String(entry["peer_id"])
		var peer := entry["peer"] as StreamPeerTCP
		if _evicted_tcp_peers.has(peer_id):
			_evicted_tcp_peers.erase(peer_id)
			leave_by_peer(peer_id)
			if peer != null:
				peer.disconnect_from_host()
			continue
		var buf: PackedByteArray = entry["buffer"]
		var drain := GatewayTcpCodec.drain_incoming_envelopes(peer, buf)
		if drain.get("disconnected", false):
			leave_by_peer(peer_id)
			if peer != null:
				peer.disconnect_from_host()
			continue

		entry["buffer"] = drain["buffer"]
		var envelopes: Array = drain["envelopes"]
		var close_peer := false
		for req_var: Variant in envelopes:
			var req: Dictionary = req_var as Dictionary
			var resp := _handle_client_message(peer_id, req)
			var send_err := GatewayTcpCodec.send_envelope(peer, resp)
			if send_err != OK:
				close_peer = true
				break
			handled += 1

		if close_peer:
			leave_by_peer(peer_id)
			peer.disconnect_from_host()
		else:
			keep_peers.append(entry)

	_peers = keep_peers
	return handled


func _handle_client_message(peer_id: String, req: Dictionary) -> Dictionary:
	var req_id := String(req.get("request_id", "")).strip_edges()
	var msg_type := String(req.get("message_type", "")).strip_edges()
	var check := CityEntryProtocol.validate_client_request(req)
	if not check.get("ok", false):
		return CityEntryProtocol.make_response(
			req_id,
			msg_type,
			false,
			{},
			String(check.get("code", "ERR_INVALID_REQUEST")),
			String(check.get("error", "Invalid city request."))
		)

	match msg_type:
		CityEntryProtocol.MSG_CITY_ENTER:
			var enter_res := enter_with_ticket(peer_id, req)
			if not enter_res.get("ok", false):
				return CityEntryProtocol.make_response(
					req_id,
					msg_type,
					false,
					{},
					String(enter_res.get("code", "ERR_SPAWN_FAILED")),
					String(enter_res.get("error", "Failed spawning into city."))
				)
			return CityEntryProtocol.make_response(req_id, msg_type, true, {
				"spawn": enter_res["client_spawn"],
				"sim_session": enter_res["sim_session"]
			})
		CityEntryProtocol.MSG_CITY_LEAVE:
			var char_id := int(req["payload"]["character_id"])
			if int(_peer_to_character.get(peer_id, 0)) != char_id:
				return CityEntryProtocol.make_response(
					req_id,
					msg_type,
					false,
					{},
					"ERR_UNAUTHORIZED_LEAVE",
					"Peer does not own character %d." % char_id
				)
			var leave_res := leave_character(char_id, true)
			return CityEntryProtocol.make_response(
				req_id,
				msg_type,
				leave_res.get("ok", false),
				{"released": leave_res.get("ok", false)},
				String(leave_res.get("code", "")),
				String(leave_res.get("error", ""))
			)
		CityEntryProtocol.MSG_CITY_TRANSFER:
			var xfer_res := begin_character_transfer(peer_id, req)
			if not xfer_res.get("ok", false):
				return CityEntryProtocol.make_response(
					req_id,
					msg_type,
					false,
					{},
					String(xfer_res.get("code", "ERR_TRANSFER_FAILED")),
					String(xfer_res.get("error", "City transfer failed."))
				)
			return CityEntryProtocol.make_response(req_id, msg_type, true, {
				"transfer": xfer_res["transfer"]
			})
		CityEntryProtocol.MSG_CITY_ABORT_TRANSFER:
			var ab_res := abort_character_transfer(peer_id, req)
			if not ab_res.get("ok", false):
				return CityEntryProtocol.make_response(
					req_id,
					msg_type,
					false,
					{},
					String(ab_res.get("code", "ERR_TRANSFER_ABORT_FAILED")),
					String(ab_res.get("error", "Failed aborting city transfer."))
				)
			return CityEntryProtocol.make_response(req_id, msg_type, true, {
				"restored": true,
				"spawn": ab_res["spawn"],
				"sim_session": ab_res["sim_session"]
			})
		CityEntryProtocol.MSG_REFRESH_SIM_TOKEN:
			var rf_char_id := int(req["payload"]["character_id"])
			var rf_res := refresh_sim_token(peer_id, rf_char_id)
			if not rf_res.get("ok", false):
				return CityEntryProtocol.make_response(
					req_id,
					msg_type,
					false,
					{},
					String(rf_res.get("code", "ERR_SIM_REFRESH_FAILED")),
					String(rf_res.get("error", "Failed refreshing sim token."))
				)
			return CityEntryProtocol.make_response(req_id, msg_type, true, {
				"sim_session": rf_res["sim_session"]
			})
		_:
			return CityEntryProtocol.make_response(req_id, msg_type, false, {}, "ERR_UNKNOWN_MESSAGE", "Unsupported message.")
