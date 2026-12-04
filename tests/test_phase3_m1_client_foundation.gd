extends SceneTree
## Automated verification suite for Phase 3 Milestone 1: Client Foundation.
## Boots main.tscn, launches live OS Gateway + Oakland processes, and tests menu -> auth -> lobby -> join -> leave flows.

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


func _pick_free_port(start_port: int = 19500) -> int:
	for port: int in range(start_port, start_port + 150):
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
			var stop_path := String(p.get("stop", ""))
			if not stop_path.is_empty():
				_write_file(stop_path, "stop\n")
			var deadline := Time.get_ticks_msec() + 5000
			while OS.is_process_running(pid) and Time.get_ticks_msec() < deadline:
				OS.delay_msec(25)
			if OS.is_process_running(pid):
				OS.kill(pid)
	_procs.clear()


func _wait_gateway_ready(gw_port: int, pid: int, timeout_ms: int = 12000) -> bool:
	var deadline := Time.get_ticks_msec() + timeout_ms
	while Time.get_ticks_msec() < deadline:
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
	var deadline := Time.get_ticks_msec() + timeout_ms
	while Time.get_ticks_msec() < deadline:
		if pid <= 0 or not OS.is_process_running(pid):
			return false
		var c := GatewayTcpClient.new()
		if c.connect_to_gateway("127.0.0.1", gw_port, 250).get("ok", false):
			var res := c.list_shards()
			c.disconnect_from_gateway()
			if res.get("ok", false):
				for s_var: Variant in res.get("data", {}).get("shards", []):
					var s: Dictionary = s_var as Dictionary
					if String(s.get("shard_id", "")) == shard_id:
						if bool(s.get("cities", {}).get(city_id, {}).get("available", false)):
							return true
		OS.delay_msec(40)
	return false


func _pump_frames(count: int = 3) -> void:
	for _i: int in range(count):
		await process_frame


func _run() -> void:
	print("=== Phase 3 Milestone 1: Client Foundation Test ===")
	var test_dir := OS.get_user_data_dir().path_join("test_phase3_m1_client_%d" % int(Time.get_unix_time_from_system()))
	var db_dir := test_dir.path_join("db")
	var logs_dir := test_dir.path_join("logs")
	_cleanup_tree(test_dir)
	DirAccess.make_dir_recursive_absolute(db_dir)
	DirAccess.make_dir_recursive_absolute(logs_dir)

	var secret_file := test_dir.path_join("p3m1.secret")
	_write_file(secret_file, "phase3_m1_test_secret_1929\n")

	var gw_port := _pick_free_port(19500)
	var oak_port := _pick_free_port(19540)
	var godot_exe := OS.get_executable_path()
	var project_root := ProjectSettings.globalize_path("res://")

	var gw_stop := test_dir.path_join("gw.stop")
	var oak_stop := test_dir.path_join("oak.stop")
	var gw_pid := OS.create_process(godot_exe, PackedStringArray([
		"--headless", "--log-file", logs_dir.path_join("gw.log"), "--path", project_root,
		"--script", "res://scripts/server/gateway/gateway_main.gd", "--",
		"--gateway-db-dir=%s" % db_dir, "--gateway-port=%d" % gw_port,
		"--gateway-secret-file=%s" % secret_file, "--gateway-pbkdf2-iters=1000",
		"--gateway-no-shutdown-backup", "--shutdown-file=%s" % gw_stop
	]))
	if gw_pid > 0:
		_procs.append({"pid": gw_pid, "stop": gw_stop})

	var gw_ok := _wait_gateway_ready(gw_port, gw_pid)
	_assert(gw_ok, "OS Gateway process failed becoming ready.")

	var oak_pid := -1
	if gw_ok:
		oak_pid = OS.create_process(godot_exe, PackedStringArray([
			"--headless", "--log-file", logs_dir.path_join("oak.log"), "--path", project_root,
			"--script", "res://scripts/server/city/city_main.gd", "--",
			"--shard-id=shard_01", "--city-id=oakland", "--city-port=%d" % oak_port,
			"--gateway-port=%d" % gw_port, "--city-secret-file=%s" % secret_file,
			"--shutdown-file=%s" % oak_stop
		]))
		if oak_pid > 0:
			_procs.append({"pid": oak_pid, "stop": oak_stop})
		_assert(_wait_city_online(gw_port, "shard_01", "oakland", oak_pid), "OS Oakland process failed registering ONLINE.")

	# Instantiate real main.tscn ClientApp!
	var main_packed := load("res://scenes/boot/main.tscn") as PackedScene
	_assert(main_packed != null, "Failed loading res://scenes/boot/main.tscn")
	var app := main_packed.instantiate() as ClientApp
	root.add_child(app)
	await _pump_frames(2)

	# 1. Verify MainMenuScreen & Gateway endpoint configuration
	_assert(app.get_current_screen_name() == "MAIN_MENU", "Expected initial screen MAIN_MENU.")
	var menu := app.get_active_view() as MainMenuScreen
	_assert(menu != null, "Expected MainMenuScreen active view.")
	var coord := app.get_coordinator()
	coord.connect_timeout_ms = 600
	_assert(coord.set_gateway_endpoint("", 7100).get("ok", true) == false, "Empty host must fail validation.")
	# Unreachable endpoint shows crisp connection failure without crashing or local fallback.
	_assert(coord.set_gateway_endpoint("127.0.0.1", _pick_free_port(19690)).get("ok", false), "Failed setting dead test port.")
	menu.set_coordinator(coord)
	menu._on_ping_pressed()
	_assert(menu._status_label.text.find("Unable to reach Gateway") != -1, "Dead Gateway ping must surface reachable connection error.")

	_assert(coord.set_gateway_endpoint("127.0.0.1", gw_port).get("ok", false), "Failed setting live test Gateway endpoint.")
	menu.set_coordinator(coord)
	menu._on_ping_pressed()
	_assert(menu._status_label.text.find("Gateway ONLINE") != -1, "MainMenu health check must report Gateway ONLINE.")
	menu._on_enter_pressed()
	await _pump_frames(2)

	# 2. Verify AuthScreen (empty input, registration + auto login, bad password error, valid login)
	_assert(app.get_current_screen_name() == "AUTH", "Expected transition to AUTH screen.")
	var auth := app.get_active_view() as AuthScreen
	_assert(auth != null, "Expected AuthScreen active view.")
	_assert(not auth.submit_login("", "").get("ok", true), "Empty login must fail cleanly.")

	var reg := auth.submit_registration("ClientTestUser", "UnderPass!1929")
	_assert(reg.get("ok", false), "AuthScreen account registration + auto-login failed: %s" % reg.get("error", ""))
	await _pump_frames(2)
	_assert(app.get_current_screen_name() == "LOBBY", "Successful auth must transition to LOBBY screen.")

	var lobby := app.get_active_view() as LobbyScreen
	_assert(lobby != null, "Expected LobbyScreen active view.")
	lobby._on_logout_pressed()
	await _pump_frames(2)
	_assert(app.get_current_screen_name() == "AUTH", "Logout must return to AUTH screen.")

	auth = app.get_active_view() as AuthScreen
	var bad_pw := auth.submit_login("ClientTestUser", "WrongPass!999")
	_assert(not bad_pw.get("ok", true), "Wrong password must be rejected on AuthScreen.")
	_assert(auth.submit_login("ClientTestUser", "UnderPass!1929").get("ok", false), "Re-login failed.")
	await _pump_frames(2)
	_assert(app.get_current_screen_name() == "LOBBY", "Valid login must transition to LOBBY.")

	# 3. Verify LobbyScreen shard/city status, character creation, offline city rejection, & Oakland join-ticket entry!
	lobby = app.get_active_view() as LobbyScreen
	var ch_oak := lobby.create_character_from_values("Grove_Gus", "shard_01", "oakland", {"coat": "wool", "hat": "fedora"})
	_assert(ch_oak.get("ok", false), "Character creation for Grove_Gus failed: %s" % ch_oak.get("error", ""))
	var dup_char := lobby.create_character_from_values("grove_gus", "shard_01", "oakland")
	_assert(not dup_char.get("ok", true), "Duplicate character name must fail with error feedback.")

	var ch_chi := lobby.create_character_from_values("Halsted_Hal", "shard_01", "chicago")
	_assert(ch_chi.get("ok", false), "Character creation for Halsted_Hal failed.")
	lobby.select_shard_and_city("shard_01", "chicago")
	var off_enter := lobby.enter_selected_character()
	_assert(not off_enter.get("ok", true) and String(off_enter.get("code", "")) == "ERR_CITY_UNAVAILABLE", "Entering offline Chicago must fail cleanly.")

	# Switch back to character 0 (Grove_Gus in Oakland) and enter ONLINE Oakland OS process!
	lobby._character_list.select(0)
	lobby._on_character_selected(0)
	var oak_enter := lobby.enter_selected_character()
	_assert(oak_enter.get("ok", false), "Entering Oakland from LobbyScreen failed: %s" % oak_enter.get("error", ""))
	await _pump_frames(2)

	# 4. Verify OnlineCityWorld replaces M1 staging for walkable Oakland without exposing secrets, then leaves cleanly!
	_assert(app.get_current_screen_name() == "CITY_WORLD", "Expected transition to CITY_WORLD screen for Oakland.")
	var world_view := app.get_active_view() as OnlineCityWorld
	_assert(world_view != null, "Expected OnlineCityWorld active view.")
	_assert(world_view._header_label.text.find("Grove_Gus") != -1 and world_view._header_label.text.find("Oakland") != -1, "Online HUD header missing character/city.")
	_assert(world_view._header_label.text.find("lease_id") == -1 and world_view._status_label.text.find("account_id") == -1 and world_view._header_label.text.find("phase3_m1_test_secret_1929") == -1, "Online HUD must never expose internal secrets, account IDs, or lease IDs.")
	_assert(JSON.stringify(oak_enter).find("lease_id") == -1 and JSON.stringify(oak_enter).find("account_id") == -1 and JSON.stringify(oak_enter).find("phase3_m1_test_secret_1929") == -1, "Client spawn result must never contain internal secrets, account IDs, or lease IDs.")

	var leave_res := world_view.leave_city_safely()
	_assert(leave_res.get("ok", false), "Safe city leave from OnlineCityWorld failed.")
	await _pump_frames(2)
	_assert(app.get_current_screen_name() == "LOBBY", "Leave city must return smoothly to LOBBY.")

	# 5. Live Gateway disconnect + restart recovery while user remains on LobbyScreen!
	_stop_all_procs()
	lobby = app.get_active_view() as LobbyScreen
	var lost_gw_refresh := lobby.refresh_all()
	_assert(not lost_gw_refresh.get("ok", true), "Lobby refresh while Gateway stopped must fail cleanly.")
	_assert(lobby._feedback_label.text.find("Unable to reach Gateway") != -1, "Lobby must display Gateway disconnect feedback clearly.")

	# Restart Gateway + Oakland on same DB/ports -> client recovers automatically using persisted session_token!
	var gw_stop2 := test_dir.path_join("gw2.stop")
	var oak_stop2 := test_dir.path_join("oak2.stop")
	var gw_pid2 := OS.create_process(godot_exe, PackedStringArray([
		"--headless", "--log-file", logs_dir.path_join("gw2.log"), "--path", project_root,
		"--script", "res://scripts/server/gateway/gateway_main.gd", "--",
		"--gateway-db-dir=%s" % db_dir, "--gateway-port=%d" % gw_port,
		"--gateway-secret-file=%s" % secret_file, "--gateway-pbkdf2-iters=1000",
		"--gateway-no-shutdown-backup", "--shutdown-file=%s" % gw_stop2
	]))
	if gw_pid2 > 0:
		_procs.append({"pid": gw_pid2, "stop": gw_stop2})
	_assert(_wait_gateway_ready(gw_port, gw_pid2), "Restarted OS Gateway failed ready.")

	var oak_pid2 := OS.create_process(godot_exe, PackedStringArray([
		"--headless", "--log-file", logs_dir.path_join("oak2.log"), "--path", project_root,
		"--script", "res://scripts/server/city/city_main.gd", "--",
		"--shard-id=shard_01", "--city-id=oakland", "--city-port=%d" % oak_port,
		"--gateway-port=%d" % gw_port, "--city-secret-file=%s" % secret_file,
		"--shutdown-file=%s" % oak_stop2
	]))
	if oak_pid2 > 0:
		_procs.append({"pid": oak_pid2, "stop": oak_stop2})
	_assert(_wait_city_online(gw_port, "shard_01", "oakland", oak_pid2), "Restarted OS Oakland failed ONLINE.")

	_assert(lobby.refresh_all().get("ok", false), "Lobby refresh after Gateway restart must recover cleanly.")
	lobby._character_list.select(0)
	lobby._on_character_selected(0)
	var oak_reenter := lobby.enter_selected_character()
	_assert(oak_reenter.get("ok", false), "Enter Oakland after leave & Gateway restart must succeed: %s" % oak_reenter.get("error", ""))
	await _pump_frames(2)
	(app.get_active_view() as OnlineCityWorld).leave_city_safely()
	await _pump_frames(2)

	# Clean teardown of scene tree & child OS processes
	app.queue_free()
	await _pump_frames(3)
	_stop_all_procs()
	_cleanup_tree(test_dir)

	if _failures.is_empty():
		print("PHASE 3 MILESTONE 1 CLIENT FOUNDATION TEST PASSED.")
		quit(0)
	else:
		printerr("PHASE 3 MILESTONE 1 CLIENT FOUNDATION TEST FAILED (%d failures)." % _failures.size())
		quit(1)
