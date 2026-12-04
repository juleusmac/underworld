class_name ClientSessionCoordinator
extends Node
## Client-side coordinator wrapping GatewayLobbyClient & CityEntryClient cleanly for UI screens.
## Holds zero SQLite access, zero internal secrets, and zero client-authoritative state.

signal auth_state_changed(is_authenticated: bool)
signal shards_updated(shards: Array)
signal characters_updated(characters: Array)
signal city_session_entered(spawn_payload: Dictionary)
signal city_session_left()

var gateway_host: String = GatewayConfig.DEFAULT_LISTEN_HOST
var gateway_port: int = GatewayConfig.DEFAULT_LISTEN_PORT
var connect_timeout_ms: int = 1500

var _lobby: GatewayLobbyClient = GatewayLobbyClient.new()
var _city_client: CityEntryClient = CityEntryClient.new()
var _cached_shards: Array = []
var _cached_characters: Array = []
var _active_spawn: Dictionary = {}
var _last_ticket_info: Dictionary = {}


func _exit_tree() -> void:
	shutdown_connections()


func set_gateway_endpoint(host: String, port: int) -> Dictionary:
	var clean_host := host.strip_edges()
	if clean_host.is_empty():
		return {"ok": false, "code": "ERR_INVALID_HOST", "error": "Gateway host cannot be empty."}
	if port < 1 or port > 65535:
		return {"ok": false, "code": "ERR_INVALID_PORT", "error": "Gateway port must be between 1 and 65535."}
	if clean_host != gateway_host or port != gateway_port:
		_lobby.disconnect_from_gateway()
	gateway_host = clean_host
	gateway_port = port
	return {"ok": true}


func get_username() -> String:
	return _lobby.get_username()


func is_authenticated() -> bool:
	return _lobby.is_authenticated()


func is_gateway_connected() -> bool:
	return _lobby.is_connected_to_gateway()


func get_cached_shards() -> Array:
	return _cached_shards.duplicate(true)


func get_cached_characters() -> Array:
	return _cached_characters.duplicate(true)


func get_active_spawn() -> Dictionary:
	return _active_spawn.duplicate(true)


func get_last_ticket_info() -> Dictionary:
	return _last_ticket_info.duplicate(true)


func ensure_gateway_connected() -> Dictionary:
	if _lobby.is_connected_to_gateway():
		return {"ok": true}
	var conn := _lobby.connect_to_gateway(gateway_host, gateway_port, connect_timeout_ms)
	if not conn.get("ok", false):
		return {
			"ok": false,
			"code": String(conn.get("code", "ERR_CONNECT_FAILED")),
			"error": "Unable to reach Gateway at %s:%d — %s" % [
				gateway_host, gateway_port, String(conn.get("error", "Connection failed."))
			]
		}
	return {"ok": true}


func check_gateway_health() -> Dictionary:
	var conn := ensure_gateway_connected()
	if not conn.get("ok", false):
		return conn
	return _lobby.get_transport().health_ping()


func register_account(username: String, password: String) -> Dictionary:
	var conn := ensure_gateway_connected()
	if not conn.get("ok", false):
		return conn
	return _lobby.register(username, password)


func login_account(username: String, password: String) -> Dictionary:
	var conn := ensure_gateway_connected()
	if not conn.get("ok", false):
		return conn
	var res := _lobby.login(username, password)
	if res.get("ok", false):
		auth_state_changed.emit(true)
	return res


func logout_account() -> Dictionary:
	leave_active_city()
	var res := _lobby.logout()
	_cached_shards.clear()
	_cached_characters.clear()
	_active_spawn.clear()
	_last_ticket_info.clear()
	auth_state_changed.emit(false)
	return res


func shutdown_connections() -> void:
	leave_active_city()
	_lobby.disconnect_from_gateway()
	_cached_shards.clear()
	_cached_characters.clear()
	_last_ticket_info.clear()


func _call_authenticated_gateway(rpc_fn: Callable) -> Dictionary:
	if not _lobby.is_authenticated():
		return {"ok": false, "code": "ERR_NOT_AUTHENTICATED", "error": "Please sign in first."}
	var conn := ensure_gateway_connected()
	if not conn.get("ok", false):
		return conn
	var res: Dictionary = rpc_fn.call() as Dictionary
	if not res.get("ok", false) and String(res.get("code", "")) == "ERR_GATEWAY_DISCONNECTED":
		var reconn := _lobby.connect_to_gateway(gateway_host, gateway_port, connect_timeout_ms)
		if not reconn.get("ok", false):
			return reconn
		res = rpc_fn.call() as Dictionary
	return res


func refresh_shards() -> Dictionary:
	var res := _call_authenticated_gateway(func() -> Dictionary:
		return _lobby.list_shards()
	)
	if res.get("ok", false):
		_cached_shards = (res.get("data", {}).get("shards", []) as Array).duplicate(true)
		shards_updated.emit(_cached_shards)
	return res


func refresh_characters() -> Dictionary:
	var res := _call_authenticated_gateway(func() -> Dictionary:
		return _lobby.list_characters()
	)
	if res.get("ok", false):
		_cached_characters = (res.get("data", {}).get("characters", []) as Array).duplicate(true)
		characters_updated.emit(_cached_characters)
	return res


func create_character(
	char_name: String,
	shard_id: String,
	starting_city_id: String = WorldTopology.DEFAULT_STARTING_CITY,
	appearance: Dictionary = {}
) -> Dictionary:
	var res := _call_authenticated_gateway(func() -> Dictionary:
		return _lobby.create_character(char_name, shard_id, starting_city_id, appearance)
	)
	if res.get("ok", false):
		refresh_characters()
	return res


func request_and_enter_city(character_id: int, shard_id: String, city_id: String) -> Dictionary:
	var jt := _call_authenticated_gateway(func() -> Dictionary:
		return _lobby.request_join_ticket(character_id, shard_id, city_id)
	)
	if not jt.get("ok", false):
		return jt

	var data: Dictionary = jt.get("data", {})
	_last_ticket_info = {
		"character_id": int(data.get("character_id", character_id)),
		"shard_id": String(data.get("shard_id", shard_id)),
		"city_id": String(data.get("city_id", city_id)),
		"city_host": String(data.get("city_host", "")),
		"city_port": int(data.get("city_port", 0)),
		"expires_at": int(data.get("expires_at", 0))
	}

	var conn := _city_client.connect_to_city(
		String(data.get("city_host", "")),
		int(data.get("city_port", 0)),
		connect_timeout_ms
	)
	if not conn.get("ok", false):
		return conn

	var enter_res := _city_client.enter_city(String(data.get("join_ticket", "")))
	if not enter_res.get("ok", false):
		_city_client.disconnect_from_city()
		return enter_res

	_active_spawn = (enter_res.get("data", {}).get("spawn", {}) as Dictionary).duplicate(true)
	city_session_entered.emit(_active_spawn)
	return {"ok": true, "spawn": _active_spawn}


func leave_active_city() -> Dictionary:
	var res: Dictionary = {"ok": true, "not_in_city": true}
	if not _active_spawn.is_empty():
		var char_id := int(_active_spawn.get("identity", {}).get("character_id", 0))
		if char_id > 0 and _city_client.is_connected_to_city():
			res = _city_client.leave_city(char_id)
		_city_client.disconnect_from_city()
		_active_spawn.clear()
		city_session_left.emit()
	return res


func recover_stranded_transfer(character_id: int) -> Dictionary:
	return _call_authenticated_gateway(func() -> Dictionary:
		return _lobby.recover_transfer(character_id)
	)


func get_lobby_client() -> GatewayLobbyClient:
	return _lobby


func get_city_entry_client() -> CityEntryClient:
	return _city_client
