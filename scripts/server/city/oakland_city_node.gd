class_name OaklandCityNode
extends RefCounted
## Dedicated Oakland city simulation node inside an official shard (shard_01 or shard_02).
## Coordinates Gateway registration, heartbeat, authoritative ticket claims, and Oakland spawn handoff.

const CITY_ID := "oakland"

var _controller: CityNodeController = null
var _spawn_manager: CitySpawnSessionManager = null
var _last_error: String = ""


func _init(
	shard_id: String,
	listen_host: String,
	listen_port: int,
	gateway_host: String,
	gateway_port: int,
	internal_secret: String = "",
	node_instance_id: String = "",
	heartbeat_interval_sec: int = 5
) -> void:
	_controller = CityNodeController.new(
		shard_id,
		CITY_ID,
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
	return CITY_ID


func get_last_error() -> String:
	return _last_error


func is_running() -> bool:
	return _controller.is_registered() and _spawn_manager.is_listening()


func startup(now_ts: int = -1) -> Dictionary:
	_last_error = ""
	var listen_res := _spawn_manager.start_client_listener()
	if not listen_res.get("ok", false):
		_last_error = String(listen_res.get("error", "Failed binding Oakland client listener."))
		return listen_res

	var reg_res := _controller.connect_and_register(now_ts)
	if not reg_res.get("ok", false):
		_spawn_manager.stop_client_listener()
		_last_error = String(reg_res.get("error", "Oakland registration with Gateway failed."))
		return reg_res

	return {
		"ok": true,
		"shard_id": _controller.shard_id,
		"city_id": CITY_ID,
		"listen_host": _controller.listen_host,
		"listen_port": _controller.listen_port,
		"registration": reg_res
	}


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
	_spawn_manager.despawn_all_and_release()
	_spawn_manager.stop_client_listener()
	return _controller.shutdown(reason)
