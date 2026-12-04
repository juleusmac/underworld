class_name GatewayClientInterface
extends RefCounted
## Typed interface defining all Client and City-to-Gateway operations.
## Concrete transports (loopback/IPC/TCP in Stage 3+) implement `_dispatch(request)`.

var _internal_secret: String = ""


func set_internal_secret(secret: String) -> void:
	_internal_secret = secret.strip_edges()


func get_internal_secret() -> String:
	return _internal_secret


func _make_city_request(
	message_type: String,
	payload: Dictionary,
	shard_id: String,
	city_id: String,
	request_id: String = ""
) -> Dictionary:
	return GatewayProtocol.make_request(
		message_type, payload, shard_id, city_id, request_id, -1, _internal_secret
	)


func _dispatch(_request: Dictionary) -> Dictionary:
	return GatewayProtocol.make_error_response(
		String(_request.get("request_id", "")),
		String(_request.get("message_type", "")),
		"ERR_NOT_IMPLEMENTED",
		"Gateway transport _dispatch() is not implemented."
	)


func send_validated(request: Dictionary) -> Dictionary:
	var check := GatewayProtocol.validate_request_envelope(request)
	if not check.get("ok", false):
		return GatewayProtocol.make_error_response(
			String(request.get("request_id", "")),
			String(request.get("message_type", "")),
			String(check.get("code", "ERR_INVALID_REQUEST")),
			String(check.get("error", "Invalid request envelope."))
		)
	var response := _dispatch(request)
	var resp_check := GatewayProtocol.validate_response_envelope(response)
	if not resp_check.get("ok", false):
		return GatewayProtocol.make_error_response(
			String(request.get("request_id", "")),
			String(request.get("message_type", "")),
			String(resp_check.get("code", "ERR_INVALID_RESPONSE")),
			String(resp_check.get("error", "Gateway returned malformed response."))
		)
	return response


func health_ping() -> Dictionary:
	return send_validated(GatewayProtocol.make_request(GatewayProtocol.MSG_HEALTH_PING))


func register_city_node(
	shard_id: String,
	city_id: String,
	listen_host: String,
	listen_port: int,
	player_cap: int = WorldTopology.DEFAULT_SHARD_PLAYER_CAP,
	node_instance_id: String = "",
	boot_id: String = ""
) -> Dictionary:
	var payload := GatewayProtocol.build_register_city_payload(
		shard_id, city_id, listen_host, listen_port, player_cap, node_instance_id, boot_id
	)
	return send_validated(_make_city_request(
		GatewayProtocol.MSG_REGISTER_CITY, payload, shard_id, city_id
	))


func heartbeat_city_node(shard_id: String, city_id: String, active_players: int, uptime_sec: int = 0) -> Dictionary:
	var payload := GatewayProtocol.build_heartbeat_payload(shard_id, city_id, active_players, uptime_sec)
	return send_validated(_make_city_request(
		GatewayProtocol.MSG_HEARTBEAT_CITY, payload, shard_id, city_id
	))


func unregister_city_node(shard_id: String, city_id: String, reason: String = "shutdown") -> Dictionary:
	var payload := GatewayProtocol.build_unregister_city_payload(shard_id, city_id, reason)
	return send_validated(_make_city_request(
		GatewayProtocol.MSG_UNREGISTER_CITY, payload, shard_id, city_id
	))


func auth_register(username: String, password: String, request_id: String = "") -> Dictionary:
	return send_validated(GatewayProtocol.make_request(
		GatewayProtocol.MSG_AUTH_REGISTER,
		{"username": username, "password": password},
		"",
		"",
		request_id
	))


func auth_login(username: String, password: String) -> Dictionary:
	return send_validated(GatewayProtocol.make_request(
		GatewayProtocol.MSG_AUTH_LOGIN,
		{"username": username, "password": password}
	))


func auth_logout(session_token: String) -> Dictionary:
	return send_validated(GatewayProtocol.make_request(
		GatewayProtocol.MSG_AUTH_LOGOUT,
		{"session_token": session_token}
	))


func list_shards(session_token: String = "") -> Dictionary:
	var payload := {}
	if not session_token.strip_edges().is_empty():
		payload["session_token"] = session_token.strip_edges()
	return send_validated(GatewayProtocol.make_request(GatewayProtocol.MSG_LIST_SHARDS, payload))


func list_characters(session_token: String) -> Dictionary:
	return send_validated(GatewayProtocol.make_request(
		GatewayProtocol.MSG_LIST_CHARACTERS,
		{"session_token": session_token}
	))


func create_character(
	session_token: String,
	char_name: String,
	shard_id: String,
	starting_city_id: String = WorldTopology.DEFAULT_STARTING_CITY,
	appearance: Dictionary = {},
	request_id: String = ""
) -> Dictionary:
	return send_validated(GatewayProtocol.make_request(
		GatewayProtocol.MSG_CREATE_CHARACTER,
		{
			"session_token": session_token,
			"name": char_name,
			"shard_id": shard_id,
			"starting_city_id": starting_city_id,
			"appearance": appearance.duplicate(true)
		},
		shard_id,
		starting_city_id,
		request_id
	))


func request_join_ticket(session_token: String, character_id: int, shard_id: String, city_id: String) -> Dictionary:
	return send_validated(GatewayProtocol.make_request(
		GatewayProtocol.MSG_REQUEST_JOIN_TICKET,
		{
			"session_token": session_token,
			"character_id": character_id,
			"shard_id": shard_id,
			"city_id": city_id
		},
		shard_id,
		city_id
	))


func claim_join_ticket(join_ticket: String, shard_id: String, city_id: String) -> Dictionary:
	var payload := GatewayProtocol.build_claim_ticket_payload(join_ticket, shard_id, city_id)
	return send_validated(_make_city_request(
		GatewayProtocol.MSG_CLAIM_JOIN_TICKET, payload, shard_id, city_id
	))


func renew_session_lease(shard_id: String, city_id: String, lease_id: String) -> Dictionary:
	return send_validated(_make_city_request(
		GatewayProtocol.MSG_RENEW_LEASE,
		{"lease_id": lease_id.strip_edges()},
		shard_id,
		city_id
	))


func commit_character_state(
	shard_id: String,
	city_id: String,
	character_id: int,
	lease_id: String,
	patch: Dictionary,
	request_id: String = ""
) -> Dictionary:
	var payload := GatewayProtocol.build_commit_state_payload(character_id, lease_id, city_id, patch)
	return send_validated(_make_city_request(
		GatewayProtocol.MSG_COMMIT_STATE, payload, shard_id, city_id, request_id
	))


func begin_city_transfer(
	shard_id: String,
	character_id: int,
	lease_id: String,
	from_city_id: String,
	to_city_id: String,
	checkpoint_patch: Dictionary = {},
	request_id: String = ""
) -> Dictionary:
	var payload := GatewayProtocol.build_city_transfer_payload(
		character_id, lease_id, from_city_id, to_city_id, checkpoint_patch
	)
	return send_validated(_make_city_request(
		GatewayProtocol.MSG_BEGIN_CITY_TRANSFER, payload, shard_id, from_city_id, request_id
	))


func abort_city_transfer(
	shard_id: String,
	from_city_id: String,
	character_id: int,
	lease_id: String,
	reason: String = "transfer_aborted",
	request_id: String = ""
) -> Dictionary:
	var payload := GatewayProtocol.build_abort_city_transfer_payload(
		character_id, lease_id, from_city_id, reason
	)
	return send_validated(_make_city_request(
		GatewayProtocol.MSG_ABORT_CITY_TRANSFER, payload, shard_id, from_city_id, request_id
	))


func recover_transfer(session_token: String, character_id: int, request_id: String = "") -> Dictionary:
	return send_validated(GatewayProtocol.make_request(
		GatewayProtocol.MSG_RECOVER_TRANSFER,
		{"session_token": session_token, "character_id": character_id},
		"",
		"",
		request_id
	))


func release_session_lease(
	shard_id: String,
	city_id: String,
	character_id: int,
	lease_id: String,
	checkpoint_patch: Dictionary = {},
	request_id: String = ""
) -> Dictionary:
	var payload := GatewayProtocol.build_release_lease_payload(character_id, lease_id, checkpoint_patch)
	return send_validated(_make_city_request(
		GatewayProtocol.MSG_RELEASE_LEASE, payload, shard_id, city_id, request_id
	))
