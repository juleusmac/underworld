extends SceneTree
## Headless secondary OS client process for Milestone 4 multiplayer integration tests.
## Boots official main.tscn (ClientApp), authenticates through Gateway, enters Oakland OnlineCityWorld,
## executes movement commands from --cmd-file, and reports state snapshots to --status-file.

var _gateway_host: String = "127.0.0.1"
var _gateway_port: int = 7100
var _username: String = ""
var _password: String = ""
var _char_name: String = ""
var _shard_id: String = "shard_01"
var _city_id: String = "oakland"
var _cmd_file: String = ""
var _status_file: String = ""

var _app: ClientApp = null
var _ready_online: bool = false
var _last_cmd: String = "idle"
var _next_status_ms: int = 0
var _quitting: bool = false


func _init() -> void:
	call_deferred("_boot")


func _write_status(payload: Dictionary) -> void:
	if _status_file.is_empty():
		return
	var f := FileAccess.open(_status_file, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(payload))
		f.close()


func _boot() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--gateway-host="):
			_gateway_host = arg.substr("--gateway-host=".length()).strip_edges()
		elif arg.begins_with("--gateway-port="):
			_gateway_port = int(arg.substr("--gateway-port=".length()))
		elif arg.begins_with("--username="):
			_username = arg.substr("--username=".length()).strip_edges()
		elif arg.begins_with("--password="):
			_password = arg.substr("--password=".length()).strip_edges()
		elif arg.begins_with("--char-name="):
			_char_name = arg.substr("--char-name=".length()).strip_edges()
		elif arg.begins_with("--shard-id="):
			_shard_id = arg.substr("--shard-id=".length()).strip_edges()
		elif arg.begins_with("--city-id="):
			_city_id = arg.substr("--city-id=".length()).strip_edges()
		elif arg.begins_with("--cmd-file="):
			_cmd_file = arg.substr("--cmd-file=".length()).strip_edges()
		elif arg.begins_with("--status-file="):
			_status_file = arg.substr("--status-file=".length()).strip_edges()

	var main_packed := load("res://scenes/boot/main.tscn") as PackedScene
	_app = main_packed.instantiate() as ClientApp
	root.add_child(_app)
	await process_frame
	await process_frame

	var coord := _app.get_coordinator()
	coord.connect_timeout_ms = 2500
	coord.set_gateway_endpoint(_gateway_host, _gateway_port)

	var reg := coord.register_account(_username, _password)
	if not reg.get("ok", false) and String(reg.get("code", "")) != "ERR_USERNAME_TAKEN":
		_write_status({"ready": false, "error": "register failed: %s" % reg.get("error", "")})
		quit(1)
		return

	var login := coord.login_account(_username, _password)
	if not login.get("ok", false):
		_write_status({"ready": false, "error": "login failed: %s" % login.get("error", "")})
		quit(1)
		return

	_app.navigate_to(ClientApp.Screen.LOBBY)
	await process_frame
	var lobby := _app.get_active_view() as LobbyScreen
	var ch_res := lobby.create_character_from_values(_char_name, _shard_id, _city_id)
	if not ch_res.get("ok", false):
		_write_status({"ready": false, "error": "char create failed: %s" % ch_res.get("error", "")})
		quit(1)
		return

	var enter_res := lobby.enter_selected_character()
	if not enter_res.get("ok", false):
		_write_status({"ready": false, "error": "enter failed: %s" % enter_res.get("error", "")})
		quit(1)
		return

	await process_frame
	await process_frame
	_ready_online = true
	_publish_status()


func _publish_status() -> void:
	if _app == null:
		return
	var coord := _app.get_coordinator()
	var sim_cli := coord.get_sim_client() if coord != null else null
	var world_view := _app.get_active_view() as OnlineCityWorld
	var lp := world_view.get_local_player() if world_view != null else null
	var lp_pos := lp.global_position if lp != null else Vector3.ZERO
	var rem_dict := {}
	if world_view != null:
		for eid_var: Variant in world_view._remote_proxies.keys():
			var proxy := world_view._remote_proxies[eid_var] as RemotePlayerProxy
			if proxy != null:
				rem_dict["%d" % int(eid_var)] = {
					"name": proxy.display_name,
					"pos": [proxy.position.x, proxy.position.y, proxy.position.z]
				}
	var char_id := int(coord.get_active_spawn().get("identity", {}).get("character_id", 0)) if coord != null else 0
	_write_status({
		"ready": _ready_online and _app.get_current_screen_name() == "CITY_WORLD",
		"screen": _app.get_current_screen_name(),
		"char_id": char_id,
		"entity_id": sim_cli.get_local_entity_id() if sim_cli != null else 0,
		"sim_authenticated": sim_cli.is_sim_authenticated() if sim_cli != null else false,
		"paused": sim_cli.is_simulation_paused() if sim_cli != null else false,
		"pos": [lp_pos.x, lp_pos.y, lp_pos.z],
		"remote_count": rem_dict.size(),
		"remotes": rem_dict
	})


func _process(_delta: float) -> bool:
	if _quitting or not _ready_online:
		return false

	if not _cmd_file.is_empty() and FileAccess.file_exists(_cmd_file):
		var cmd := FileAccess.get_file_as_string(_cmd_file).strip_edges()
		if cmd != _last_cmd:
			_last_cmd = cmd
			_apply_cmd(cmd)

	var now_ms := Time.get_ticks_msec()
	if now_ms >= _next_status_ms:
		_next_status_ms = now_ms + 80
		_publish_status()
	return false


func _apply_cmd(cmd: String) -> void:
	for act: String in PlayerMovementSpec.get_required_actions():
		Input.action_release(act)
	match cmd:
		"move_west":
			Input.action_press("move_left")
		"move_east":
			Input.action_press("move_right")
		"move_north":
			Input.action_press("move_forward")
		"sprint_west":
			Input.action_press("move_left")
			Input.action_press("sprint")
		"quit":
			_quitting = true
			if _app != null and _app.get_active_view() is OnlineCityWorld:
				(_app.get_active_view() as OnlineCityWorld).leave_city_safely()
			if _app != null:
				_app.queue_free()
			quit(0)
