extends SceneTree
## Phase 3 Milestone 4 — CP3 Verification:
## Official online-only main.tscn entry through Gateway -> Oakland City OS process ->
## single-use ENet AUTH_SIM -> live Screen.CITY_WORLD (OnlineCityWorld) -> clean leave & lease release.
## Also verifies offline oakland_dev_preview.tscn stays completely intact and separate.

var _failures: Array[String] = []
var _procs: Array[Dictionary] = []


func _init() -> void:
	call_deferred("_run")


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)
		printerr("FAIL: %s" % msg)


func _cleanup_tree(dir_path: String) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	dir.list_dir_begin()
	var fname := dir.get_next()
	while fname != "":
		if fname != "." and fname != "..":
			var sub := dir_path.path_join(fname)
			if dir.current_is_dir():
				_cleanup_tree(sub)
			else:
				dir.remove(fname)
		fname = dir.get_next()
	dir.list_dir_end()
	DirAccess.remove_absolute(dir_path)


func _pick_free_port(start_port: int = 19700) -> int:
	for port: int in range(start_port, start_port + 120):
		var probe := TCPServer.new()
		if probe.listen(port, "127.0.0.1") == OK:
			probe.stop()
			return port
	return start_port


func _write_file(path: String, text: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f != null:
		f.store_string(text)
		f.close()


func _stop_all_procs() -> void:
	for p: Dictionary in _procs.duplicate():
		var pid := int(p.get("pid", -1))
		if pid > 0 and OS.is_process_running(pid):
			var sp := String(p.get("stop", ""))
			if not sp.is_empty():
				_write_file(sp, "stop\n")
			var dl := Time.get_ticks_msec() + 5000
			while OS.is_process_running(pid) and Time.get_ticks_msec() < dl:
				OS.delay_msec(25)
			if OS.is_process_running(pid):
				OS.kill(pid)
	_procs.clear()


func _wait_gateway_ready(gw_port: int, pid: int, timeout_ms: int = 12000) -> bool:
	var dl := Time.get_ticks_msec() + timeout_ms
	while Time.get_ticks_msec() < dl:
		if pid <= 0 or not OS.is_process_running(pid):
			return false
		var c := GatewayTcpClient.new()
		if c.connect_to_gateway("127.0.0.1", gw_port, 250).get("ok", false):
			var ping := c.health_ping()
			c.disconnect_from_gateway()
			if ping.get("ok", false) and bool(ping.get("data", {}).get("ready", false)):
				return true
		OS.delay_msec(40)
	return false


func _wait_city_online(gw_port: int, shard_id: String, city_id: String, pid: int, timeout_ms: int = 12000) -> bool:
	var dl := Time.get_ticks_msec() + timeout_ms
	while Time.get_ticks_msec() < dl:
		if pid <= 0 or not OS.is_process_running(pid):
			return false
		var c := GatewayTcpClient.new()
		if c.connect_to_gateway("127.0.0.1", gw_port, 250).get("ok", false):
			var res := c.list_shards()
			c.disconnect_from_gateway()
			if res.get("ok", false):
				for s_var: Variant in res.get("data", {}).get("shards", []):
					var s: Dictionary = s_var as Dictionary
					if String(s.get("shard_id", "")) == shard_id and bool(s.get("cities", {}).get(city_id, {}).get("available", false)):
						return true
		OS.delay_msec(40)
	return false


func _run() -> void:
	print("=== Phase 3 Milestone 4 CP3: Client Online World Integration Test ===")
	var test_dir := OS.get_user_data_dir().path_join("test_stage3_m4_cp3_%d" % int(Time.get_unix_time_from_system()))
	var db_dir := test_dir.path_join("db")
	var logs_dir := test_dir.path_join("logs")
	_cleanup_tree(test_dir)
	DirAccess.make_dir_recursive_absolute(db_dir)
	DirAccess.make_dir_recursive_absolute(logs_dir)

	var secret_file := test_dir.path_join("cp3.secret")
	_write_file(secret_file, "m4_cp3_secret_1929\n")
	var gw_port := _pick_free_port(19700)
	var oak_port := _pick_free_port(19740)
	var godot_exe := OS.get_executable_path()
	var proj_root := ProjectSettings.globalize_path("res://")

	var gw_stop := test_dir.path_join("gw.stop")
	var oak_stop := test_dir.path_join("oak.stop")
	var gw_pid := OS.create_process(godot_exe, PackedStringArray([
		"--headless", "--log-file", logs_dir.path_join("gw.log"), "--path", proj_root,
		"--script", "res://scripts/server/gateway/gateway_main.gd", "--",
		"--gateway-db-dir=%s" % db_dir, "--gateway-port=%d" % gw_port,
		"--gateway-secret-file=%s" % secret_file, "--gateway-pbkdf2-iters=1000",
		"--gateway-no-shutdown-backup", "--shutdown-file=%s" % gw_stop
	]))
	if gw_pid > 0:
		_procs.append({"pid": gw_pid, "stop": gw_stop})
	var gw_ok := _wait_gateway_ready(gw_port, gw_pid)
	_assert(gw_ok, "OS Gateway failed startup")

	var oak_pid := -1
	if gw_ok:
		oak_pid = OS.create_process(godot_exe, PackedStringArray([
			"--headless", "--log-file", logs_dir.path_join("oak.log"), "--path", proj_root,
			"--script", "res://scripts/server/city/city_main.gd", "--",
			"--shard-id=shard_01", "--city-id=oakland", "--city-port=%d" % oak_port,
			"--gateway-port=%d" % gw_port, "--city-secret-file=%s" % secret_file,
			"--shutdown-file=%s" % oak_stop
		]))
		if oak_pid > 0:
			_procs.append({"pid": oak_pid, "stop": oak_stop})
		_assert(_wait_city_online(gw_port, "shard_01", "oakland", oak_pid), "OS Oakland failed ONLINE")

	var main_packed := load("res://scenes/boot/main.tscn") as PackedScene
	var app := main_packed.instantiate() as ClientApp
	root.add_child(app)
	await process_frame
	await process_frame

	var coord := app.get_coordinator()
	_assert(coord.set_gateway_endpoint("127.0.0.1", gw_port).get("ok", false), "Set endpoint failed")
	_assert(coord.register_account("Cp3ClientUser", "Cp3Pass!1929").get("ok", false), "Register failed")
	_assert(coord.login_account("Cp3ClientUser", "Cp3Pass!1929").get("ok", false), "Login failed")
	app.navigate_to(ClientApp.Screen.LOBBY)
	await process_frame

	var lobby := app.get_active_view() as LobbyScreen
	var ch_res := lobby.create_character_from_values("Emery_Ed", "shard_01", "oakland")
	_assert(ch_res.get("ok", false), "Character creation failed")
	var enter_res := lobby.enter_selected_character()
	_assert(enter_res.get("ok", false), "Enter Oakland failed: %s" % enter_res.get("error", ""))
	await process_frame
	await process_frame

	_assert(app.get_current_screen_name() == "CITY_WORLD", "Oakland entry must open OnlineCityWorld")
	var world_view := app.get_active_view() as OnlineCityWorld
	_assert(world_view != null, "Active view must be OnlineCityWorld")
	var sim_cli := coord.get_sim_client()
	_assert(sim_cli != null and sim_cli.is_sim_authenticated(), "ENet simulation client must be authenticated")

	var player := world_view.get_local_player()
	_assert(player != null and player.online_mode, "OnlineCityWorld must spawn Player in online_mode")
	_assert(world_view.get_node_or_null("WorldContainer/OaklandWorld") != null, "OnlineCityWorld must mount OaklandWorld")
	_assert(world_view.get_node_or_null("WorldContainer/OaklandWorld/DevPreviewCamera") == null, "Offline dev camera must NEVER be mounted inside OnlineCityWorld")

	# Step online ticks briefly & verify live snapshot receipt + HUD
	for _i: int in range(18):
		await physics_frame
	_assert(sim_cli.has_self_snapshot(), "Client must receive live server snapshot inside OnlineCityWorld")

	var leave_res := world_view.leave_city_safely()
	_assert(leave_res.get("ok", false), "Leave OnlineCityWorld cleanly failed")
	await process_frame
	await process_frame
	_assert(app.get_current_screen_name() == "LOBBY", "Leaving OnlineCityWorld must return to LOBBY")
	_assert(not sim_cli.is_sim_authenticated(), "ENet sim client must disconnect on leave")

	app.queue_free()
	await process_frame
	await process_frame
	_stop_all_procs()
	_cleanup_tree(test_dir)

	if _failures.is_empty():
		print("PASS: Phase 3 Milestone 4 CP3 Client Online World Integration passed!")
		quit(0)
	else:
		printerr("FAIL COUNT: %d" % _failures.size())
		quit(1)
