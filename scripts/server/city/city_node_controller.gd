class_name CityNodeController
extends RefCounted
## City simulation node controller (Oakland or Chicago inside an official shard).
## Owns registration, periodic heartbeat, disconnect detection, and safe reconnect without DB access.

var shard_id: String = ""
var city_id: String = ""
var listen_host: String = "127.0.0.1"
var listen_port: int = 0
var sim_listen_port: int = 0
var node_instance_id: String = ""
var gateway_host: String = "127.0.0.1"
var gateway_port: int = GatewayConfig.DEFAULT_LISTEN_PORT
var heartbeat_interval_sec: int = 5

var _client: CityGatewayClient = CityGatewayClient.new()
var _boot_id: String = ""
var _registered: bool = false
var _last_heartbeat_at: int = 0
var _started_at: int = 0
var _last_error: String = ""


func _init(
	p_shard_id: String,
	p_city_id: String,
	p_listen_host: String,
	p_listen_port: int,
	p_gateway_host: String,
	p_gateway_port: int,
	p_internal_secret: String = "",
	p_node_instance_id: String = "",
	p_heartbeat_interval_sec: int = 5
) -> void:
	shard_id = p_shard_id.strip_edges()
	city_id = p_city_id.strip_edges()
	listen_host = p_listen_host.strip_edges()
	listen_port = p_listen_port
	sim_listen_port = CityConfig.derive_sim_port(listen_port)
	gateway_host = p_gateway_host.strip_edges()
	gateway_port = p_gateway_port
	heartbeat_interval_sec = maxi(1, p_heartbeat_interval_sec)
	node_instance_id = p_node_instance_id.strip_edges()
	if node_instance_id.is_empty():
		node_instance_id = "%s_%s_%d" % [shard_id, city_id, OS.get_process_id()]
	_boot_id = Crypto.new().generate_random_bytes(8).hex_encode()
	_client.set_internal_secret(p_internal_secret)


func set_pump_callback(pump: Callable) -> void:
	_client.set_pump_callback(pump)


func get_client() -> CityGatewayClient:
	return _client


func is_registered() -> bool:
	return _registered and _client.is_gateway_connected()


func get_last_error() -> String:
	return _last_error


func connect_and_register(now_ts: int = -1) -> Dictionary:
	_last_error = ""
	_registered = false
	if not WorldTopology.is_valid_shard_id(shard_id):
		_last_error = "Invalid shard_id '%s'." % shard_id
		return {"ok": false, "code": "ERR_INVALID_SHARD", "error": _last_error}
	if not WorldTopology.is_valid_city_id(city_id):
		_last_error = "Invalid city_id '%s'." % city_id
		return {"ok": false, "code": "ERR_INVALID_CITY", "error": _last_error}

	var conn := _client.connect_to_gateway(gateway_host, gateway_port)
	if not conn.get("ok", false):
		_last_error = String(conn.get("error", "Failed connecting to Gateway."))
		return conn

	var reg := _client.register_city_node(
		shard_id,
		city_id,
		listen_host,
		listen_port,
		WorldTopology.DEFAULT_SHARD_PLAYER_CAP,
		node_instance_id,
		_boot_id
	)
	if not reg.get("ok", false):
		_last_error = String(reg.get("error", "City registration rejected by Gateway."))
		_client.disconnect_from_gateway()
		return reg

	var ts := now_ts if now_ts >= 0 else int(Time.get_unix_time_from_system())
	_registered = true
	_last_heartbeat_at = ts
	if _started_at == 0:
		_started_at = ts
	return reg


func tick(active_players: int, now_ts: int = -1) -> Dictionary:
	var ts := now_ts if now_ts >= 0 else int(Time.get_unix_time_from_system())
	if not _registered or not _client.is_gateway_connected():
		_registered = false
		return {"ok": false, "code": "ERR_CITY_DISCONNECTED", "needs_reconnect": true}

	if ts - _last_heartbeat_at < heartbeat_interval_sec:
		return {"ok": true, "heartbeat_sent": false}

	var uptime := maxi(0, ts - _started_at)
	var hb := _client.heartbeat_city_node(shard_id, city_id, active_players, uptime)
	if not hb.get("ok", false):
		_last_error = String(hb.get("error", "Heartbeat failed."))
		var code := String(hb.get("code", ""))
		if code in [
			"ERR_GATEWAY_DISCONNECTED",
			"ERR_CITY_DISCONNECTED",
			"ERR_CITY_STALE_REREGISTER_REQUIRED",
			"ERR_CITY_NOT_REGISTERED"
		]:
			_registered = false
			hb["needs_reconnect"] = true
		return hb

	_last_heartbeat_at = ts
	return {"ok": true, "heartbeat_sent": true, "response": hb}


func reconnect(now_ts: int = -1) -> Dictionary:
	_client.disconnect_from_gateway()
	_registered = false
	return connect_and_register(now_ts)


func claim_player_ticket(join_ticket: String) -> Dictionary:
	if not is_registered():
		return {"ok": false, "code": "ERR_CITY_NOT_REGISTERED", "error": "City node must be registered before claiming player tickets."}
	return _client.claim_join_ticket(join_ticket, shard_id, city_id)


func renew_player_lease(lease_id: String) -> Dictionary:
	if not is_registered():
		return {"ok": false, "code": "ERR_CITY_NOT_REGISTERED", "error": "City node must be registered."}
	return _client.renew_session_lease(shard_id, city_id, lease_id)


func commit_player_state(character_id: int, lease_id: String, patch: Dictionary, request_id: String = "") -> Dictionary:
	if not is_registered():
		return {"ok": false, "code": "ERR_CITY_NOT_REGISTERED", "error": "City node must be registered."}
	return _client.commit_character_state(shard_id, city_id, character_id, lease_id, patch, request_id)


func release_player_lease(
	character_id: int,
	lease_id: String,
	checkpoint_patch: Dictionary = {},
	request_id: String = ""
) -> Dictionary:
	if not is_registered():
		return {"ok": false, "code": "ERR_CITY_NOT_REGISTERED", "error": "City node must be registered."}
	return _client.release_session_lease(shard_id, city_id, character_id, lease_id, checkpoint_patch, request_id)


func begin_player_transfer(
	character_id: int,
	lease_id: String,
	to_city_id: String,
	checkpoint_patch: Dictionary = {},
	request_id: String = ""
) -> Dictionary:
	if not is_registered():
		return {"ok": false, "code": "ERR_CITY_NOT_REGISTERED", "error": "City node must be registered before initiating transfer."}
	return _client.begin_city_transfer(shard_id, character_id, lease_id, city_id, to_city_id, checkpoint_patch, request_id)


func abort_player_transfer(
	character_id: int,
	lease_id: String,
	reason: String = "transfer_aborted",
	request_id: String = ""
) -> Dictionary:
	if not is_registered():
		return {"ok": false, "code": "ERR_CITY_NOT_REGISTERED", "error": "City node must be registered before aborting transfer."}
	return _client.abort_city_transfer(shard_id, city_id, character_id, lease_id, reason, request_id)


func simulate_unexpected_disconnect() -> void:
	_registered = false
	_client.disconnect_from_gateway()


func shutdown(reason: String = "shutdown") -> Dictionary:
	var res: Dictionary = {"ok": true, "was_registered": _registered}
	if _registered and _client.is_gateway_connected():
		res = _client.unregister_city_node(shard_id, city_id, reason)
	_registered = false
	_client.disconnect_from_gateway()
	_client.set_pump_callback(Callable())
	return res
