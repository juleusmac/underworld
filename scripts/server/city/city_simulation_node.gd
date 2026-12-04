class_name CitySimulationNode
extends RefCounted
## Shared base controller for city simulation processes (Oakland or Chicago inside an official shard).
## Coordinates client TCP listener, Gateway registration, heartbeats, ticket claims, and spawn state.

var _city_id: String = ""
var _controller: CityNodeController = null
var _spawn_manager: CitySpawnSessionManager = null
var _last_error: String = ""


func _init(
	p_city_id: String,
	p_shard_id: String,
	listen_host: String,
	listen_port: int,
	gateway_host: String,
	gateway_port: int,
	internal_secret: String = "",
	node_instance_id: String = "",
	heartbeat_interval_sec: int = 5
) -> void:
	_city_id = p_city_id.strip_edges()
	_controller = CityNodeController.new(
		p_shard_id,
		_city_id,
		listen_host,
		listen_port,
		gateway_host,
		gateway_port,
		internal_secret,
		node_instance_id,
		heartbeat_interval_sec
	)
	_spawn_manager = CitySpawnSessionManager.new(_controller)


func set_pump_callback(pump: Callable) -> void:
	_controller.set_pump_callback(pump)


func get_controller() -> CityNodeController:
	return _controller


func get_spawn_manager() -> CitySpawnSessionManager:
	return _spawn_manager


func get_shard_id() -> String:
	return _controller.shard_id


func get_city_id() -> String:
	return _city_id


func get_last_error() -> String:
	return _last_error


func is_running() -> bool:
	return _controller.is_registered() and _spawn_manager.is_listening()


func startup(now_ts: int = -1) -> Dictionary:
	_last_error = ""
	if not WorldTopology.is_valid_shard_id(_controller.shard_id):
		_last_error = "Invalid official shard_id '%s'." % _controller.shard_id
		return {"ok": false, "code": "ERR_INVALID_SHARD", "error": _last_error}
	if not WorldTopology.is_valid_city_id(_city_id):
		_last_error = "Invalid city_id '%s'." % _city_id
		return {"ok": false, "code": "ERR_INVALID_CITY", "error": _last_error}

	var listen_res := _spawn_manager.start_client_listener()
	if not listen_res.get("ok", false):
		_last_error = String(listen_res.get("error", "Failed binding %s client listener." % _city_id))
		return listen_res

	var reg_res := _controller.connect_and_register(now_ts)
	if not reg_res.get("ok", false):
		_spawn_manager.stop_client_listener()
		_last_error = String(reg_res.get("error", "%s registration with Gateway failed." % _city_id))
		return reg_res

	return {
		"ok": true,
		"shard_id": _controller.shard_id,
		"city_id": _city_id,
		"listen_host": _controller.listen_host,
		"listen_port": _controller.listen_port,
		"registration": reg_res
	}


func reconnect(gateway_port_override: int = -1, now_ts: int = -1) -> Dictionary:
	_last_error = ""
	if gateway_port_override > 0:
		_controller.gateway_port = gateway_port_override
	if not _spawn_manager.is_listening():
		var listen_res := _spawn_manager.start_client_listener()
		if not listen_res.get("ok", false):
			_last_error = String(listen_res.get("error", "Failed binding %s client listener." % _city_id))
			return listen_res
	var rec_res := _controller.reconnect(now_ts)
	if not rec_res.get("ok", false):
		_last_error = String(rec_res.get("error", "%s reconnect failed." % _city_id))
	return rec_res


func poll(now_ts: int = -1) -> Dictionary:
	var client_msgs := _spawn_manager.poll_clients()
	var hb_res := _controller.tick(_spawn_manager.get_active_player_count(), now_ts)
	return {
		"ok": hb_res.get("ok", false),
		"client_messages_handled": client_msgs,
		"active_players": _spawn_manager.get_active_player_count(),
		"heartbeat": hb_res
	}


func shutdown(reason: String = "shutdown") -> Dictionary:
	_spawn_manager.set_post_claim_test_hook(Callable())
	_spawn_manager.despawn_all_and_release()
	_spawn_manager.stop_client_listener()
	return _controller.shutdown(reason)
