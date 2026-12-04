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
var _last_error: String = ""
var _post_claim_test_hook: Callable = Callable()


func _init(controller: CityNodeController) -> void:
	_controller = controller


func get_last_error() -> String:
	return _last_error


func set_post_claim_test_hook(hook: Callable) -> void:
	## Optional test hook invoked after Gateway claim to simulate malformed state or mid-entry failures.
	_post_claim_test_hook = hook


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

	var record := {
		"character_id": claimed_char_id,
		"account_id": claimed_account_id,
		"lease_id": claimed_lease,
		"peer_id": client_peer_id,
		"expires_at": expires_at,
		"handoff": handoff,
		"structured_handoff": structured_handoff,
		"client_spawn": client_spawn,
		"last_position": CitySpawnContract.extract_spawn_vector(handoff)
	}
	_active_players[claimed_char_id] = record
	if not client_peer_id.is_empty():
		_peer_to_character[client_peer_id] = claimed_char_id

	return {
		"ok": true,
		"character_id": claimed_char_id,
		"client_spawn": client_spawn,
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


func leave_character(character_id: int, commit_pose: bool = true) -> Dictionary:
	if not _active_players.has(character_id):
		return {"ok": false, "code": "ERR_CHARACTER_NOT_SPAWNED", "error": "Character %d is not spawned in city." % character_id}

	var rec: Dictionary = _active_players[character_id]
	var lease_id := String(rec["lease_id"])
	var peer_id := String(rec.get("peer_id", ""))
	var pos: Vector3 = rec.get("last_position", CitySpawnContract.get_default_spawn_position(_controller.city_id))
	var patch := CitySpawnContract.build_pose_checkpoint_patch(pos) if commit_pose else {}

	_active_players.erase(character_id)
	if not peer_id.is_empty() and _peer_to_character.get(peer_id, 0) == character_id:
		_peer_to_character.erase(peer_id)

	if _controller != null and _controller.is_registered():
		return _controller.release_player_lease(character_id, lease_id, patch)
	return {"ok": true, "local_only": true}


func leave_by_peer(peer_id: String) -> void:
	if not _peer_to_character.has(peer_id):
		return
	var char_id := int(_peer_to_character[peer_id])
	leave_character(char_id, true)


func despawn_all_and_release() -> void:
	var ids: Array = _active_players.keys().duplicate()
	for id_var: Variant in ids:
		leave_character(int(id_var), true)
	_peer_to_character.clear()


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
				"spawn": enter_res["client_spawn"]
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
		_:
			return CityEntryProtocol.make_response(req_id, msg_type, false, {}, "ERR_UNKNOWN_MESSAGE", "Unsupported message.")
