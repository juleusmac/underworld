extends SceneTree
## Standalone headless OS CLI entrypoint for Oakland and Chicago city simulation processes.
## Reuses CitySimulationNode / OaklandCityNode / ChicagoCityNode with zero SQLite dependencies.

var _config: CityConfig = null
var _node: CitySimulationNode = null
var _quit_after_ready: bool = false
var _shutdown_file: String = ""
var _started_cleanly: bool = false
var _shutting_down: bool = false
var _next_reconnect_msec: int = 0
var _logged_gw_loss: bool = false


func _init() -> void:
	call_deferred("_boot")


func _boot() -> void:
	var user_args := OS.get_cmdline_user_args()
	for arg: String in user_args:
		if arg == "--quit-after-ready":
			_quit_after_ready = true
		elif arg.begins_with("--shutdown-file="):
			_shutdown_file = arg.substr("--shutdown-file=".length()).strip_edges()

	_config = CityConfig.from_cmdline_args(user_args)
	var val := _config.validate()
	if not val.get("ok", false):
		printerr("CITY_CONFIG_INVALID code=%s error=%s" % [
			String(val.get("code", "ERR_INVALID_CONFIG")),
			String(val.get("error", "Invalid city config"))
		])
		quit(1)
		return

	_node = _config.create_city_node()
	if _node == null:
		printerr("CITY_STARTUP_FAILED code=ERR_INVALID_CONFIG error=Failed constructing city node.")
		quit(1)
		return

	# Match Godot physics timing to authoritative 30 Hz city simulation (Requirement #2).
	Engine.physics_ticks_per_second = SimProtocol.SIM_TICK_HZ
	Engine.max_physics_steps_per_frame = 4
	_node.attach_sim_world(root)

	var start_res := _node.startup()
	if not start_res.get("ok", false):
		printerr("CITY_STARTUP_FAILED shard_id=%s city_id=%s code=%s error=%s" % [
			_config.shard_id,
			_config.city_id,
			String(start_res.get("code", "ERR_STARTUP_FAILED")),
			String(start_res.get("error", _node.get_last_error()))
		])
		quit(1)
		return

	_started_cleanly = true
	print("CITY_READY %s" % JSON.stringify(_config.get_public_summary()))

	if _quit_after_ready:
		_stop_and_quit()


func _stop_and_quit() -> void:
	if _shutting_down:
		return
	_shutting_down = true
	if _node != null:
		_node.shutdown("graceful_shutdown")
		print("CITY_STOPPED clean=true shard_id=%s city_id=%s" % [_node.get_shard_id(), _node.get_city_id()])
	else:
		print("CITY_STOPPED clean=true")
	quit(0)


func _notification(what: int) -> void:
	if what == Node.NOTIFICATION_WM_CLOSE_REQUEST:
		_stop_and_quit()


func _physics_process(delta: float) -> bool:
	if _shutting_down or not _started_cleanly or _node == null:
		return false
	_node.step_physics_tick(delta)
	return false


func _process(_delta: float) -> bool:
	if _shutting_down:
		return true
	if not _shutdown_file.is_empty() and FileAccess.file_exists(_shutdown_file):
		_stop_and_quit()
		return true
	if not _started_cleanly or _node == null:
		return false

	var handled := 0
	if _node.is_running():
		var poll_res := _node.poll()
		handled = int(poll_res.get("client_messages_handled", 0)) + int(poll_res.get("enet_events_handled", 0))
		if not poll_res.get("ok", false) or not _node.is_running():
			_logged_gw_loss = true
			_next_reconnect_msec = Time.get_ticks_msec() + _config.reconnect_interval_ms
			printerr("CITY_GATEWAY_DISCONNECTED shard_id=%s city_id=%s" % [_node.get_shard_id(), _node.get_city_id()])
	else:
		var sp := _node.get_spawn_manager()
		handled = sp.poll_clients()
		var es := _node.get_enet_server()
		if es.is_listening():
			handled += es.poll_network(sp, _node.get_sim_world())
		_node.handle_gateway_unavailable()
		var now_msec := Time.get_ticks_msec()
		if now_msec >= _next_reconnect_msec:
			var rec := _node.reconnect()
			if rec.get("ok", false):
				_logged_gw_loss = false
				print("CITY_RECONNECTED %s" % JSON.stringify(_config.get_public_summary()))
			else:
				if not _logged_gw_loss:
					_logged_gw_loss = true
				_next_reconnect_msec = now_msec + _config.reconnect_interval_ms

	if handled == 0 and _node.get_enet_server().get_connected_peer_count() == 0:
		OS.delay_msec(2)
	return false


func _finalize() -> void:
	if _node != null and not _shutting_down:
		_node.shutdown("finalize")
