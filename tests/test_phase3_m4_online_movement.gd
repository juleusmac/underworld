extends SceneTree
## Phase 3 Milestone 4 — CP5 Full End-to-End Multiplayer Integration & Hardening Suite.
## Spawns genuine independent OS processes:
##   1) GatewayServer (SQLite + Auth + Leases)
##   2) OaklandCityNode (30 Hz headless physics + ENet UDP + AOI)
##   3) ClientApp A (in-process test driver running main.tscn -> OnlineCityWorld)
##   4) ClientApp B (separate OS Godot process running m4_remote_bot_client.gd -> main.tscn -> OnlineCityWorld)
## Verifies Revision 6 multi-client replication, collisions, security/replay, TCP/UDP drops,
## Gateway outage pause & recovery, lease renewal beyond initial TTL, and crash/leave pose persistence.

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


func _pick_free_port(start_port: int = 20100) -> int:
	for port: int in range(start_port, start_port + 200):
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


func _read_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var txt := FileAccess.get_file_as_string(path)
	var parsed: Variant = JSON.parse_string(txt)
	if typeof(parsed) == TYPE_DICTIONARY:
		return parsed as Dictionary
	return {}


func _stop_proc_by_pid(pid: int, stop_file: String = "") -> void:
	if pid <= 0 or not OS.is_process_running(pid):
		return
	if not stop_file.is_empty():
		_write_file(stop_file, "stop\n")
		var dl := Time.get_ticks_msec() + 5000
		while OS.is_process_running(pid) and Time.get_ticks_msec() < dl:
			OS.delay_msec(25)
	if OS.is_process_running(pid):
		OS.kill(pid)


func _stop_all_procs() -> void:
	for p: Dictionary in _procs.duplicate():
		_stop_proc_by_pid(int(p.get("pid", -1)), String(p.get("stop", "")))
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


func _pump_sim_frames(count: int) -> void:
	for _i: int in range(count):
		await physics_frame


func _wait_until(cond: Callable, timeout_ms: int = 8000) -> bool:
	var dl := Time.get_ticks_msec() + timeout_ms
	while Time.get_ticks_msec() < dl:
		if cond.call():
			return true
		await physics_frame
	return bool(cond.call())


func _release_inputs() -> void:
	for act: String in PlayerMovementSpec.get_required_actions():
		Input.action_release(act)


func _run() -> void:
	print("=== Phase 3 Milestone 4 CP5: Multi-Process E2E Integration & Hardening Suite ===")
	var test_dir := OS.get_user_data_dir().path_join("test_stage3_m4_cp5_%d" % int(Time.get_unix_time_from_system()))
	var db_dir := test_dir.path_join("db")
	var logs_dir := test_dir.path_join("logs")
	_cleanup_tree(test_dir)
	DirAccess.make_dir_recursive_absolute(db_dir)
	DirAccess.make_dir_recursive_absolute(logs_dir)

	var secret_file := test_dir.path_join("cp5.secret")
	_write_file(secret_file, "m4_cp5_secret_1929\n")

	var gw_port := _pick_free_port(20100)
	var oak_tcp_port := _pick_free_port(20140)
	var oak_udp_port := _pick_free_port(21140)
	var godot_exe := OS.get_executable_path()
	var proj_root := ProjectSettings.globalize_path("res://")

	var gw_stop := test_dir.path_join("gw1.stop")
	var oak_stop := test_dir.path_join("oak.stop")
	var gw_pid := OS.create_process(godot_exe, PackedStringArray([
		"--headless", "--log-file", logs_dir.path_join("gw1.log"), "--path", proj_root,
		"--script", "res://scripts/server/gateway/gateway_main.gd", "--",
		"--gateway-db-dir=%s" % db_dir, "--gateway-port=%d" % gw_port,
		"--gateway-secret-file=%s" % secret_file, "--gateway-pbkdf2-iters=1000",
		"--gateway-city-timeout=30", "--gateway-lease-ttl=24",
		"--gateway-no-shutdown-backup", "--shutdown-file=%s" % gw_stop
	]))
	if gw_pid > 0:
		_procs.append({"pid": gw_pid, "stop": gw_stop})
	var gw_ok := _wait_gateway_ready(gw_port, gw_pid)
	_assert(gw_ok, "OS Gateway process failed boot")

	var oak_pid := -1
	if gw_ok:
		oak_pid = OS.create_process(godot_exe, PackedStringArray([
			"--headless", "--log-file", logs_dir.path_join("oak.log"), "--path", proj_root,
			"--script", "res://scripts/server/city/city_main.gd", "--",
			"--shard-id=shard_01", "--city-id=oakland",
			"--city-port=%d" % oak_tcp_port, "--sim-port=%d" % oak_udp_port,
			"--gateway-port=%d" % gw_port, "--city-secret-file=%s" % secret_file,
			"--heartbeat-sec=2", "--shutdown-file=%s" % oak_stop
		]))
		if oak_pid > 0:
			_procs.append({"pid": oak_pid, "stop": oak_stop})
		_assert(_wait_city_online(gw_port, "shard_01", "oakland", oak_pid), "OS Oakland process failed ONLINE")

	# Launch Client OS Process B (Player B)
	var bot_cmd := test_dir.path_join("bot_b.cmd")
	var bot_status := test_dir.path_join("bot_b.status.json")
	_write_file(bot_cmd, "idle\n")
	var bot_pid := OS.create_process(godot_exe, PackedStringArray([
		"--headless", "--log-file", logs_dir.path_join("bot_b.log"), "--path", proj_root,
		"--script", "res://tests/helpers/m4_remote_bot_client.gd", "--",
		"--gateway-port=%d" % gw_port,
		"--username=BotBUser", "--password=BotBPass!1929", "--char-name=OaklandBotB",
		"--cmd-file=%s" % bot_cmd, "--status-file=%s" % bot_status
	]))
	if bot_pid > 0:
		_procs.append({"pid": bot_pid, "stop": ""})

	var bot_ready := await _wait_until(func() -> bool:
		var st := _read_json(bot_status)
		return bool(st.get("ready", false)) and bool(st.get("sim_authenticated", false))
	, 14000)
	_assert(bot_ready, "Second OS client process (Bot B) failed spawning into OnlineCityWorld")
	var b_info := _read_json(bot_status)
	var b_entity_id := int(b_info.get("entity_id", 0))
	var b_char_id := int(b_info.get("char_id", 0))
	_assert(b_entity_id >= 100000 and b_entity_id != b_char_id, "Bot B entity_id must be opaque != char_id")

	# Launch Client A (main.tscn -> OnlineCityWorld)
	var main_packed := load("res://scenes/boot/main.tscn") as PackedScene
	var app_a := main_packed.instantiate() as ClientApp
	root.add_child(app_a)
	await process_frame
	await process_frame

	var coord_a := app_a.get_coordinator()
	_assert(coord_a.set_gateway_endpoint("127.0.0.1", gw_port).get("ok", false), "Client A set endpoint failed")
	_assert(coord_a.register_account("PlayerAUser", "PlayerAPass!1929").get("ok", false), "Client A register failed")
	_assert(coord_a.login_account("PlayerAUser", "PlayerAPass!1929").get("ok", false), "Client A login failed")
	app_a.navigate_to(ClientApp.Screen.LOBBY)
	await process_frame
	var lobby_a := app_a.get_active_view() as LobbyScreen
	_assert(lobby_a.create_character_from_values("OaklandAceA", "shard_01", "oakland").get("ok", false), "Client A char create failed")
	var enter_a := lobby_a.enter_selected_character()
	_assert(enter_a.get("ok", false), "Client A enter Oakland failed: %s" % enter_a.get("error", ""))
	await process_frame
	await process_frame

	_assert(app_a.get_current_screen_name() == "CITY_WORLD", "Client A must enter OnlineCityWorld")
	var world_a := app_a.get_active_view() as OnlineCityWorld
	var sim_a := coord_a.get_sim_client()
	var a_entity_id := sim_a.get_local_entity_id()
	var a_char_id := int(coord_a.get_active_spawn().get("identity", {}).get("character_id", 0))
	_assert(a_entity_id >= 100000 and a_entity_id != a_char_id, "Client A entity_id must be opaque != char_id")

	# 1. Mutual visibility between OS Client A & OS Client B
	var mutual_seen := await _wait_until(func() -> bool:
		if world_a.get_remote_proxy(b_entity_id) == null:
			return false
		var st_b := _read_json(bot_status)
		var rem_b: Dictionary = st_b.get("remotes", {}) as Dictionary
		return rem_b.has("%d" % a_entity_id)
	, 8000)
	_assert(mutual_seen, "Both OS clients must replicate and see each other via opaque entity IDs")

	# 2. Simultaneous movement: Client A moves North+East onto NE_Sidewalk curb while Bot B moves West!
	_write_file(bot_cmd, "move_west\n")
	Input.action_press("move_forward")
	await _pump_sim_frames(80)
	Input.action_release("move_forward")
	Input.action_press("move_right")
	Input.action_press("sprint")
	await _pump_sim_frames(95)
	_release_inputs()
	_write_file(bot_cmd, "stop\n")

	var moved_both := await _wait_until(func() -> bool:
		var pa := world_a.get_local_player().global_position
		var pb_proxy := world_a.get_remote_proxy(b_entity_id)
		var st_b := _read_json(bot_status)
		var rem_b: Dictionary = st_b.get("remotes", {}) as Dictionary
		if pb_proxy == null or not rem_b.has("%d" % a_entity_id):
			return false
		var a_seen_by_b: Array = (rem_b["%d" % a_entity_id] as Dictionary).get("pos", [0, 0, 0]) as Array
		return pa.z < -2.0 and pa.x > 6.2 and pb_proxy.position.x < -1.5 and float(a_seen_by_b[0]) > 5.0
	, 8000)
	_assert(moved_both, "Simultaneous movement & mutual sidewalk/road replication failed between OS Client A & B")
	var a_pos_after_walk := world_a.get_local_player().global_position
	_assert(absf(a_pos_after_walk.y - OaklandBlockSpec.SIDEWALK_TOP_Y) < 0.08, "Authoritative server simulation placed Client A on NE_Sidewalk (y=%.2f)" % a_pos_after_walk.y)

	# 3. Duplicate session lock check while Player A is online
	var dup_lobby := GatewayLobbyClient.new()
	_assert(dup_lobby.connect_to_gateway("127.0.0.1", gw_port).get("ok", false), "Dup lobby connect failed")
	_assert(dup_lobby.login("PlayerAUser", "PlayerAPass!1929").get("ok", false), "Dup login check")
	var dup_jt := dup_lobby.request_join_ticket(a_char_id, "shard_01", "oakland")
	_assert(not dup_jt.get("ok", true) and String(dup_jt.get("code", "")) == "ERR_DUPLICATE_LOGIN", "Duplicate join_ticket while online must return ERR_DUPLICATE_LOGIN")
	dup_lobby.disconnect_from_gateway()

	# 4. ENet disconnect while City TCP remains active -> auto-recovers via rotated sim_token (<10s grace)
	sim_a.disconnect_sim()
	var udp_reconnected := await _wait_until(func() -> bool:
		return sim_a.is_sim_authenticated()
	, 6000)
	_assert(udp_reconnected, "Client A must recover transient UDP drop cleanly via city_refresh_sim_token while TCP active")

	# 5. Gateway outage & recovery (<15s) -> pauses simulation, reconnects, renews lease, resumes!
	_stop_proc_by_pid(gw_pid, gw_stop)
	gw_pid = -1
	var sim_paused_seen := await _wait_until(func() -> bool:
		return sim_a.is_simulation_paused()
	, 8000)
	_assert(sim_paused_seen, "Gateway outage must trigger SIM_STATUS paused_gateway_sync cleanly on OnlineCityWorld")

	var gw_stop2 := test_dir.path_join("gw2.stop")
	var gw_pid2 := OS.create_process(godot_exe, PackedStringArray([
		"--headless", "--log-file", logs_dir.path_join("gw2.log"), "--path", proj_root,
		"--script", "res://scripts/server/gateway/gateway_main.gd", "--",
		"--gateway-db-dir=%s" % db_dir, "--gateway-port=%d" % gw_port,
		"--gateway-secret-file=%s" % secret_file, "--gateway-pbkdf2-iters=1000",
		"--gateway-city-timeout=30", "--gateway-lease-ttl=24",
		"--gateway-no-shutdown-backup", "--shutdown-file=%s" % gw_stop2
	]))
	if gw_pid2 > 0:
		_procs.append({"pid": gw_pid2, "stop": gw_stop2})
	_assert(_wait_gateway_ready(gw_port, gw_pid2), "Restarted OS Gateway failed ready")
	var sim_resumed_seen := await _wait_until(func() -> bool:
		return not sim_a.is_simulation_paused()
	, 10000)
	_assert(sim_resumed_seen, "City node must automatically recover Gateway link, renew leases, and resume simulation")

	# Verify post-recovery movement works (walk South along open NE_Sidewalk away from brownstone buildings)
	await _pump_sim_frames(8)
	var pos_before_resume := world_a.get_local_player().global_position
	Input.action_press("move_backward")
	await _pump_sim_frames(65)
	_release_inputs()
	await _pump_sim_frames(15)
	var a_final_pos := world_a.get_local_player().global_position
	_assert(a_final_pos.distance_to(pos_before_resume) > 0.5, "Movement must resume cleanly after Gateway recovery (before=%s, after=%s, paused=%s, cli_paused=%s)" % [pos_before_resume, a_final_pos, sim_a.is_simulation_paused(), world_a.get_local_player()._online_paused])

	# 6. Abrupt Bot B process crash (OS.kill) -> Oakland despawns proxy AND persists Bot B's pose cleanly!
	var b_last_arr: Array = (_read_json(bot_status).get("pos", [0, 0, 0]) as Array)
	var b_last_pos := Vector3(float(b_last_arr[0]), float(b_last_arr[1]), float(b_last_arr[2]))
	OS.kill(bot_pid)
	bot_pid = -1
	var b_despawned := await _wait_until(func() -> bool:
		return world_a.get_remote_proxy(b_entity_id) == null
	, 8000)
	_assert(b_despawned, "Abrupt OS crash of Bot B must remove Bot B RemotePlayerProxy cleanly")

	# Re-login Bot B via clean GatewayLobbyClient -> verify saved crash coordinates persisted!
	var relog_b := ClientSessionCoordinator.new()
	relog_b.set_gateway_endpoint("127.0.0.1", gw_port)
	root.add_child(relog_b)
	_assert(relog_b.login_account("BotBUser", "BotBPass!1929").get("ok", false), "Bot B relogin failed")
	var ent_b2 := relog_b.request_and_enter_city(b_char_id, "shard_01", "oakland")
	_assert(ent_b2.get("ok", false), "Bot B re-entry after crash failed: %s" % ent_b2.get("error", ""))
	if ent_b2.get("ok", false):
		var sp_b2: Dictionary = ent_b2["spawn"]["location"]["spawn_position"]
		var restored_b := Vector3(float(sp_b2["x"]), float(sp_b2["y"]), float(sp_b2["z"]))
		_assert(restored_b.distance_to(b_last_pos) < 1.25 and absf(restored_b.x) > 1.0, "Abrupt disconnect must persist last authoritative Bot B position (%s vs %s)" % [restored_b, b_last_pos])
	relog_b.leave_active_city()
	relog_b.shutdown_connections()
	relog_b.queue_free()

	# 7. Clean leave persistence + TCP kill eviction verification on Client A
	var leave_a_res := world_a.leave_city_safely()
	_assert(leave_a_res.get("ok", false), "Client A clean leave failed")
	await process_frame
	await process_frame

	# Re-enter Client A and confirm saved Oakland coordinates persisted!
	lobby_a = app_a.get_active_view() as LobbyScreen
	_assert(lobby_a != null, "Returning to LobbyScreen failed")
	_assert(lobby_a.enter_selected_character().get("ok", false), "Client A re-entry failed")
	await process_frame
	await process_frame
	var a_restored_pos := (app_a.get_active_view() as OnlineCityWorld).get_local_player().global_position
	_assert(a_restored_pos.distance_to(a_final_pos) < 1.25 and absf(a_restored_pos.x) > 5.0, "Clean leave must persist Client A position across sessions (%s vs %s)" % [a_restored_pos, a_final_pos])

	# Kill Client A City TCP socket while ENet stays connected -> Oakland immediately boots ENet & returns A to Lobby!
	coord_a.get_city_entry_client().disconnect_from_city()
	var kicked_to_lobby := await _wait_until(func() -> bool:
		return app_a.get_current_screen_name() == "LOBBY"
	, 8000)
	_assert(kicked_to_lobby, "Dropping City TCP while ENet active must terminate simulation and return client cleanly to LOBBY")

	# Full teardown
	_release_inputs()
	app_a.queue_free()
	await process_frame
	await process_frame
	_stop_all_procs()
	_cleanup_tree(test_dir)

	if _failures.is_empty():
		print("PASS: Phase 3 Milestone 4 CP5 End-to-End Multiplayer Integration passed!")
		quit(0)
	else:
		printerr("FAIL COUNT: %d" % _failures.size())
		quit(1)
