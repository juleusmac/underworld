extends SceneTree
## Checkpoint 8 Multi-Process OS Integration Suite.
## Launches independent Godot OS processes for Gateway, Oakland, and Chicago over real TCP,
## exercising the full player journey, cross-city transfers, process crashes, restarts, and recovery.

var _failures: Array[String] = []
var _tracked_procs: Array[Dictionary] = []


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


func _pick_free_port(start_port: int = 18800) -> int:
	for port: int in range(start_port, start_port + 250):
		var probe := TCPServer.new()
		if probe.listen(port, "127.0.0.1") == OK:
			probe.stop()
			return port
	return start_port


func _read_text_safe(path: String) -> String:
	if path.is_empty() or not FileAccess.file_exists(path):
		return ""
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return ""
	var text := f.get_as_text()
	f.close()
	return text


func _write_text_safe(path: String, content: String) -> bool:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(content)
	f.close()
	return true


func _spawn_gateway(
	logs_dir: String,
	ctrl_dir: String,
	db_dir: String,
	secret_file: String,
	gw_port: int,
	tag: String,
	extra_args: Array[String] = []
) -> Dictionary:
	var godot_exe := OS.get_executable_path()
	var project_root := ProjectSettings.globalize_path("res://")
	var log_path := logs_dir.path_join("gw_%s.log" % tag)
	var stop_path := ctrl_dir.path_join("gw_%s.stop" % tag)
	if FileAccess.file_exists(stop_path):
		DirAccess.remove_absolute(stop_path)

	var args: Array[String] = [
		"--headless",
		"--log-file", log_path,
		"--path", project_root,
		"--script", "res://scripts/server/gateway/gateway_main.gd",
		"--",
		"--gateway-db-dir=%s" % db_dir,
		"--gateway-port=%d" % gw_port,
		"--gateway-secret-file=%s" % secret_file,
		"--gateway-pbkdf2-iters=1000",
		"--gateway-no-shutdown-backup",
		"--shutdown-file=%s" % stop_path
	]
	for a: String in extra_args:
		args.append(a)

	var pid := OS.create_process(godot_exe, PackedStringArray(args))
	var proc := {
		"name": "gateway_%s" % tag,
		"pid": pid,
		"port": gw_port,
		"log_file": log_path,
		"shutdown_file": stop_path
	}
	if pid > 0:
		_tracked_procs.append(proc)
	return proc


func _spawn_city(
	logs_dir: String,
	ctrl_dir: String,
	shard_id: String,
	city_id: String,
	city_port: int,
	gw_port: int,
	secret_file: String,
	tag: String,
	extra_args: Array[String] = []
) -> Dictionary:
	var godot_exe := OS.get_executable_path()
	var project_root := ProjectSettings.globalize_path("res://")
	var log_path := logs_dir.path_join("%s_%s_%s.log" % [shard_id, city_id, tag])
	var stop_path := ctrl_dir.path_join("%s_%s_%s.stop" % [shard_id, city_id, tag])
	if FileAccess.file_exists(stop_path):
		DirAccess.remove_absolute(stop_path)

	var args: Array[String] = [
		"--headless",
		"--log-file", log_path,
		"--path", project_root,
		"--script", "res://scripts/server/city/city_main.gd",
		"--",
		"--shard-id=%s" % shard_id,
		"--city-id=%s" % city_id,
		"--city-port=%d" % city_port,
		"--gateway-port=%d" % gw_port,
		"--city-secret-file=%s" % secret_file,
		"--heartbeat-sec=1",
		"--reconnect-ms=200",
		"--shutdown-file=%s" % stop_path
	]
	for a: String in extra_args:
		args.append(a)

	var pid := OS.create_process(godot_exe, PackedStringArray(args))
	var proc := {
		"name": "%s_%s_%s" % [shard_id, city_id, tag],
		"pid": pid,
		"port": city_port,
		"shard_id": shard_id,
		"city_id": city_id,
		"log_file": log_path,
		"shutdown_file": stop_path
	}
	if pid > 0:
		_tracked_procs.append(proc)
	return proc


func _wait_gateway_ready(proc: Dictionary, timeout_ms: int = 12000) -> bool:
	var pid := int(proc.get("pid", -1))
	var gw_port := int(proc.get("port", 0))
	var deadline := Time.get_ticks_msec() + timeout_ms
	while Time.get_ticks_msec() < deadline:
		if pid <= 0 or not OS.is_process_running(pid):
			return false
		var probe := GatewayTcpClient.new()
		var conn := probe.connect_to_gateway("127.0.0.1", gw_port, 250)
		if conn.get("ok", false):
			var ping := probe.health_ping()
			probe.disconnect_from_gateway()
			if ping.get("ok", false) and bool(ping.get("data", {}).get("ready", false)):
				return true
		OS.delay_msec(40)
	return false


func _query_shard_city_state(gw_port: int, shard_id: String, city_id: String) -> Dictionary:
	var c := GatewayTcpClient.new()
	var conn := c.connect_to_gateway("127.0.0.1", gw_port, 500)
	if not conn.get("ok", false):
		return {}
	var res := c.list_shards()
	c.disconnect_from_gateway()
	if not res.get("ok", false):
		return {}
	for s_var: Variant in res.get("data", {}).get("shards", []):
		var s: Dictionary = s_var as Dictionary
		if String(s.get("shard_id", "")) == shard_id:
			var cities: Dictionary = s.get("cities", {})
			if cities.has(city_id):
				var info: Dictionary = (cities[city_id] as Dictionary).duplicate(true)
				info["_shard_summary"] = s
				return info
	return {}


func _wait_city_online(gw_port: int, shard_id: String, city_id: String, proc: Dictionary = {}, timeout_ms: int = 12000) -> bool:
	var pid := int(proc.get("pid", -1))
	var deadline := Time.get_ticks_msec() + timeout_ms
	while Time.get_ticks_msec() < deadline:
		if pid > 0 and not OS.is_process_running(pid):
			return false
		var st := _query_shard_city_state(gw_port, shard_id, city_id)
		if bool(st.get("available", false)) and String(st.get("state_name", "")) == "ONLINE":
			return true
		OS.delay_msec(50)
	return false


func _wait_city_unavailable(gw_port: int, shard_id: String, city_id: String, expected_state: String = "", timeout_ms: int = 5000) -> bool:
	var deadline := Time.get_ticks_msec() + timeout_ms
	while Time.get_ticks_msec() < deadline:
		var st := _query_shard_city_state(gw_port, shard_id, city_id)
		if not st.is_empty() and not bool(st.get("available", true)):
			if expected_state.is_empty() or String(st.get("state_name", "")) == expected_state:
				return true
		OS.delay_msec(40)
	return false


func _stop_graceful(proc: Dictionary, timeout_ms: int = 8000) -> int:
	var pid := int(proc.get("pid", -1))
	if pid <= 0 or not OS.is_process_running(pid):
		_tracked_procs.erase(proc)
		return 0
	var stop_file := String(proc.get("shutdown_file", ""))
	if not stop_file.is_empty():
		_write_text_safe(stop_file, "stop\n")
	var deadline := Time.get_ticks_msec() + timeout_ms
	while Time.get_ticks_msec() < deadline:
		if not OS.is_process_running(pid):
			var code := OS.get_process_exit_code(pid)
			_tracked_procs.erase(proc)
			return code
		OS.delay_msec(30)
	OS.kill(pid)
	OS.delay_msec(50)
	_tracked_procs.erase(proc)
	return -1


func _force_kill(proc: Dictionary) -> void:
	var pid := int(proc.get("pid", -1))
	if pid > 0 and OS.is_process_running(pid):
		OS.kill(pid)
		var deadline := Time.get_ticks_msec() + 3000
		while OS.is_process_running(pid) and Time.get_ticks_msec() < deadline:
			OS.delay_msec(20)
	_tracked_procs.erase(proc)


func _cleanup_all_processes() -> void:
	for proc: Dictionary in _tracked_procs.duplicate():
		var pid := int(proc.get("pid", -1))
		if pid > 0 and OS.is_process_running(pid):
			var stop_code := _stop_graceful(proc, 2500)
			if stop_code != 0 and OS.is_process_running(pid):
				OS.kill(pid)
				OS.delay_msec(50)
	_tracked_procs.clear()


func _spawn_client_into_city(lobby: GatewayLobbyClient, city_client: CityEntryClient, char_id: int, shard_id: String, city_id: String) -> Dictionary:
	var jt := lobby.request_join_ticket(char_id, shard_id, city_id)
	if not jt.get("ok", false):
		return jt
	var d: Dictionary = jt["data"]
	var conn := city_client.connect_to_city(String(d["city_host"]), int(d["city_port"]), 4000)
	if not conn.get("ok", false):
		return conn
	return city_client.enter_city(String(d["join_ticket"]))


func _run() -> void:
	print("=== Stage 3 Checkpoint 8: Full OS Multi-Process Integration Suite ===")
	var test_dir := OS.get_user_data_dir().path_join("test_stage3_cp8_multiproc_%d" % int(Time.get_unix_time_from_system()))
	var db_dir := test_dir.path_join("db")
	var db2_dir := test_dir.path_join("db_short")
	var logs_dir := test_dir.path_join("logs")
	var ctrl_dir := test_dir.path_join("ctrl")
	_cleanup_tree(test_dir)
	DirAccess.make_dir_recursive_absolute(db_dir)
	DirAccess.make_dir_recursive_absolute(db2_dir)
	DirAccess.make_dir_recursive_absolute(logs_dir)
	DirAccess.make_dir_recursive_absolute(ctrl_dir)

	var secret_file := test_dir.path_join("gw_cluster.secret")
	var secret_val := "multiproc_cp8_secret_1929"
	_assert(_write_text_safe(secret_file, secret_val + "\n"), "Failed writing temp secret file.")

	var gw_port := _pick_free_port(18800)
	var oak_port := _pick_free_port(18840)
	var chi_port := _pick_free_port(18860)

	# T1. Boot separate OS processes: Gateway + Oakland + Chicago on shard_01
	var gw_p := _spawn_gateway(logs_dir, ctrl_dir, db_dir, secret_file, gw_port, "main1", [
		"--gateway-city-timeout=6",
		"--gateway-ticket-ttl=15",
		"--gateway-lease-ttl=20"
	])
	_assert(_wait_gateway_ready(gw_p), "OS Gateway failed becoming ready.")
	var oak_p := _spawn_city(logs_dir, ctrl_dir, "shard_01", "oakland", oak_port, gw_port, secret_file, "boot1")
	var chi_p := _spawn_city(logs_dir, ctrl_dir, "shard_01", "chicago", chi_port, gw_port, secret_file, "boot1")
	_assert(_wait_city_online(gw_port, "shard_01", "oakland", oak_p), "OS Oakland failed registering ONLINE.")
	_assert(_wait_city_online(gw_port, "shard_01", "chicago", chi_p), "OS Chicago failed registering ONLINE.")

	var oak_st := _query_shard_city_state(gw_port, "shard_01", "oakland")
	var s1_sum: Dictionary = oak_st.get("_shard_summary", {})
	_assert(int(s1_sum.get("online_cities", 0)) == 2 and int(s1_sum.get("player_cap", 0)) == 100, "Expected shard_01 online_cities=2 and player_cap=100.")

	# T1b. Reject duplicate OS Gateway lock & duplicate OS city node process
	var godot_exe := OS.get_executable_path()
	var project_root := ProjectSettings.globalize_path("res://")
	var dup_gw_out := []
	var dup_gw_code := OS.execute(godot_exe, [
		"--headless", "--path", project_root, "--script", "res://scripts/server/gateway/gateway_main.gd", "--",
		"--gateway-db-dir=%s" % db_dir, "--gateway-port=%d" % _pick_free_port(18900), "--gateway-secret-file=%s" % secret_file, "--quit-after-ready"
	], dup_gw_out, true)
	_assert(dup_gw_code != 0 and "\n".join(dup_gw_out).find("ERR_GATEWAY_LOCKED") != -1, "Second OS Gateway process on same DB must fail with ERR_GATEWAY_LOCKED.")

	var dup_oak_out := []
	var dup_oak_code := OS.execute(godot_exe, [
		"--headless", "--path", project_root, "--script", "res://scripts/server/city/city_main.gd", "--",
		"--shard-id=shard_01", "--city-id=oakland", "--city-port=%d" % _pick_free_port(18920),
		"--gateway-port=%d" % gw_port, "--city-secret-file=%s" % secret_file, "--quit-after-ready"
	], dup_oak_out, true)
	_assert(dup_oak_code != 0 and "\n".join(dup_oak_out).find("ERR_DUPLICATE_CITY_REGISTRATION") != -1, "Duplicate OS Oakland process must be rejected while ONLINE.")

	# T2. Complete Real Multi-Process Player Journey (Login -> Oakland -> Transfer Chicago -> Transfer Oakland -> Leave -> Relogin)
	var lobby := GatewayLobbyClient.new()
	_assert(lobby.connect_to_gateway("127.0.0.1", gw_port, 4000).get("ok", false), "Lobby TCP connect to OS Gateway failed.")
	_assert(lobby.register("MultiProcPlayer", "MPPass!1929").get("ok", false), "Account register over OS TCP failed.")
	var login_res := lobby.login("MultiProcPlayer", "MPPass!1929")
	_assert(login_res.get("ok", false), "Account login over OS TCP failed.")

	var cr := lobby.create_character("CanalSt_Carl", "shard_01", "oakland", {"hat": "derby", "suit": "pinstripe"})
	_assert(cr.get("ok", false), "Character creation over OS TCP failed.")
	var char_id := int(cr.get("data", {}).get("character", {}).get("id", 0))

	var c_oak := CityEntryClient.new()
	var oak_spawn := _spawn_client_into_city(lobby, c_oak, char_id, "shard_01", "oakland")
	_assert(oak_spawn.get("ok", false), "Spawn in OS Oakland failed: %s" % oak_spawn.get("error", ""))
	if oak_spawn.get("ok", false):
		var sp: Dictionary = oak_spawn["data"]["spawn"]
		_assert(String(sp["identity"]["name"]) == "CanalSt_Carl" and String(sp["location"]["city_id"]) == "oakland", "Oakland OS spawn identity/location mismatch.")
		_assert(JSON.stringify(oak_spawn).find("lease_id") == -1 and JSON.stringify(oak_spawn).find(secret_val) == -1, "Spawn response leaked private identifiers.")

	# Save initial Oakland pose & timestamp via clean leave, then re-enter cleanly before transfer
	_assert(c_oak.leave_city(char_id).get("ok", false), "Initial Oakland leave checkpoint failed.")
	c_oak.disconnect_from_city()

	var oak_re := _spawn_client_into_city(lobby, c_oak, char_id, "shard_01", "oakland")
	_assert(oak_re.get("ok", false), "Re-enter Oakland failed: %s" % oak_re.get("error", ""))

	# Transfer Oakland OS Process -> Chicago OS Process
	var xfer_o2c := c_oak.transfer_city(char_id, "chicago")
	_assert(xfer_o2c.get("ok", false), "OS Oakland->Chicago transfer failed: %s" % xfer_o2c.get("error", ""))
	var td1: Dictionary = xfer_o2c.get("data", {}).get("transfer", {})
	_assert(int(td1.get("destination_port", 0)) == chi_port, "Expected OS Chicago port in transfer response.")
	c_oak.disconnect_from_city()

	var c_chi := CityEntryClient.new()
	_assert(c_chi.connect_to_city(String(td1.get("destination_host", "127.0.0.1")), int(td1.get("destination_port", chi_port)), 4000).get("ok", false), "TCP connect to OS Chicago failed.")
	var chi_arrive := c_chi.enter_city(String(td1.get("transfer_ticket", "")))
	_assert(chi_arrive.get("ok", false), "Arrival spawn in OS Chicago failed: %s" % chi_arrive.get("error", ""))
	if chi_arrive.get("ok", false):
		var sp_c: Dictionary = chi_arrive["data"]["spawn"]
		_assert(int(sp_c["identity"]["character_id"]) == char_id and String(sp_c["location"]["city_id"]) == "chicago", "Chicago OS arrival identity/city mismatch.")
		_assert(String(sp_c["character_state"]["appearance_json"]).find("derby") != -1, "Appearance must carry across OS transfer.")

	# Confirm duplicate login blocked while active in Chicago OS process (for both Oakland and Chicago requests)
	var dup_while_chi := lobby.request_join_ticket(char_id, "shard_01", "oakland")
	_assert(not dup_while_chi.get("ok", true) and String(dup_while_chi.get("code", "")) == "ERR_DUPLICATE_LOGIN", "Duplicate login to Oakland must be blocked while spawned in OS Chicago.")
	var dup_while_chi_same := lobby.request_join_ticket(char_id, "shard_01", "chicago")
	_assert(not dup_while_chi_same.get("ok", true) and String(dup_while_chi_same.get("code", "")) == "ERR_DUPLICATE_LOGIN", "Duplicate login to Chicago must be blocked while spawned in OS Chicago.")

	# Transfer Chicago OS Process -> Oakland OS Process
	var xfer_c2o := c_chi.transfer_city(char_id, "oakland")
	_assert(xfer_c2o.get("ok", false), "OS Chicago->Oakland transfer failed: %s" % xfer_c2o.get("error", ""))
	var td2: Dictionary = xfer_c2o.get("data", {}).get("transfer", {})
	c_chi.disconnect_from_city()

	_assert(c_oak.connect_to_city(String(td2.get("destination_host", "127.0.0.1")), int(td2.get("destination_port", oak_port)), 4000).get("ok", false), "TCP reconnect to OS Oakland failed.")
	var oak_back := c_oak.enter_city(String(td2.get("transfer_ticket", "")))
	_assert(oak_back.get("ok", false) and String(oak_back["data"]["spawn"]["location"]["city_id"]) == "oakland", "Return arrival into OS Oakland failed.")

	# Normal leave + verify persistence via fresh lobby login
	_assert(c_oak.leave_city(char_id).get("ok", false), "Final journey Oakland leave failed.")
	c_oak.disconnect_from_city()
	_assert(lobby.logout().get("ok", false), "Lobby logout failed.")
	_assert(lobby.login("MultiProcPlayer", "MPPass!1929").get("ok", false), "Second login after journey failed.")
	var list_res := lobby.list_characters()
	_assert(list_res.get("ok", false) and list_res["data"]["characters"].size() == 1 and String(list_res["data"]["characters"][0]["current_city_id"]) == "oakland", "Persisted current_city_id must remain oakland after round-trip leave.")

	# T3. Player disconnects unexpectedly -> OS city process releases Gateway lease so player can log back in
	var c_drop := CityEntryClient.new()
	_assert(_spawn_client_into_city(lobby, c_drop, char_id, "shard_01", "oakland").get("ok", false), "Spawn before player disconnect failed.")
	c_drop.disconnect_from_city()
	var relog_ok := false
	var drop_deadline := Time.get_ticks_msec() + 4000
	while Time.get_ticks_msec() < drop_deadline:
		var test_reenter := _spawn_client_into_city(lobby, c_drop, char_id, "shard_01", "oakland")
		if test_reenter.get("ok", false):
			relog_ok = true
			break
		OS.delay_msec(60)
	_assert(relog_ok, "After unexpected client disconnect, OS Oakland must release lease so player can log back in.")

	# T4. Graceful city shutdown while player active & other city remains ONLINE
	var oak_grace_exit := _stop_graceful(oak_p)
	_assert(oak_grace_exit == 0, "Graceful OS Oakland stop expected exit 0, got %d" % oak_grace_exit)
	_assert(_read_text_safe(String(oak_p["log_file"])).find("CITY_STOPPED clean=true") != -1, "Expected CITY_STOPPED clean=true in Oakland log.")
	_assert(_wait_city_unavailable(gw_port, "shard_01", "oakland", "DISCONNECTED"), "Stopped Oakland must be unavailable.")
	_assert(bool(_query_shard_city_state(gw_port, "shard_01", "chicago").get("available", false)), "Chicago OS process must stay ONLINE when Oakland shuts down.")
	c_drop.disconnect_from_city()

	var oak_p2 := _spawn_city(logs_dir, ctrl_dir, "shard_01", "oakland", oak_port, gw_port, secret_file, "boot2")
	_assert(_wait_city_online(gw_port, "shard_01", "oakland", oak_p2), "Restarted OS Oakland failed ONLINE.")

	# T5. Unexpected OS crash (OS.kill) of Oakland while player active -> orphan cleanup on restart, Chicago unaffected
	_assert(_spawn_client_into_city(lobby, c_drop, char_id, "shard_01", "oakland").get("ok", false), "Spawn before OS kill failed.")
	_force_kill(oak_p2)
	_assert(_wait_city_unavailable(gw_port, "shard_01", "oakland", "DISCONNECTED"), "Killed Oakland OS process must mark shard_01/oakland DISCONNECTED.")
	_assert(bool(_query_shard_city_state(gw_port, "shard_01", "chicago").get("available", false)), "Chicago must remain ONLINE after Oakland OS crash.")
	var blocked_dead_oak := lobby.request_join_ticket(char_id, "shard_01", "oakland")
	_assert(not blocked_dead_oak.get("ok", true) and String(blocked_dead_oak.get("code", "")) == "ERR_CITY_UNAVAILABLE", "Crashed Oakland must reject joins.")
	c_drop.disconnect_from_city()

	var oak_p3 := _spawn_city(logs_dir, ctrl_dir, "shard_01", "oakland", oak_port, gw_port, secret_file, "boot3")
	_assert(_wait_city_online(gw_port, "shard_01", "oakland", oak_p3), "Oakland recovery restart after OS.kill failed.")
	# Immediately recover/re-spawn cleanly because Gateway cleared dead Oakland boot_id's orphaned active lease!
	_assert(_spawn_client_into_city(lobby, c_drop, char_id, "shard_01", "oakland").get("ok", false), "Player must recover cleanly after crashed Oakland restarts.")

	# Crash Chicago while Oakland player is active -> Oakland remains ONLINE and active player stays valid!
	_force_kill(chi_p)
	_assert(_wait_city_unavailable(gw_port, "shard_01", "chicago", "DISCONNECTED"), "Killed Chicago OS process must mark DISCONNECTED.")
	_assert(bool(_query_shard_city_state(gw_port, "shard_01", "oakland").get("available", false)), "Oakland must stay ONLINE when Chicago crashes.")
	var chi_p2 := _spawn_city(logs_dir, ctrl_dir, "shard_01", "chicago", chi_port, gw_port, secret_file, "boot2")
	_assert(_wait_city_online(gw_port, "shard_01", "chicago", chi_p2), "Chicago recovery restart failed.")

	# T6a. Destination (Chicago OS) crashes mid-transfer -> Source (Oakland OS) restores session via abort_transfer!
	# Close T5's TCP-only client and spawn a fresh client right before T6a so unrelated Chicago restart delays
	# cannot expire the 20s PENDING_BIND token before T6a begins.
	c_drop.leave_city(char_id)
	c_drop.disconnect_from_city()
	var c_t6 := CityEntryClient.new()
	_assert(_spawn_client_into_city(lobby, c_t6, char_id, "shard_01", "oakland").get("ok", false), "Fresh Oakland spawn before T6a transfer failed.")
	var xfer_dest_crash := c_t6.transfer_city(char_id, "chicago")
	_assert(xfer_dest_crash.get("ok", false), "Transfer before Chicago crash failed: %s" % xfer_dest_crash.get("error", ""))
	_force_kill(chi_p2)
	_assert(_wait_city_unavailable(gw_port, "shard_01", "chicago", "DISCONNECTED"), "Chicago crash mid-transfer undetected.")
	var ab_res := c_t6.abort_transfer(char_id)
	_assert(ab_res.get("ok", false) and bool(ab_res.get("data", {}).get("restored", false)), "abort_transfer must restore Oakland session after Chicago OS crash.")
	var chi_p3 := _spawn_city(logs_dir, ctrl_dir, "shard_01", "chicago", chi_port, gw_port, secret_file, "boot3")
	_assert(_wait_city_online(gw_port, "shard_01", "chicago", chi_p3), "Chicago restart after abort test failed.")

	# T6b. Source (Oakland OS) crashes mid-transfer -> Destination (Chicago OS) STILL completes transfer!
	var xfer_src_crash := c_t6.transfer_city(char_id, "chicago")
	_assert(xfer_src_crash.get("ok", false), "Transfer before Oakland crash failed: %s" % xfer_src_crash.get("error", ""))
	var src_crash_ticket := String((xfer_src_crash.get("data", {}) as Dictionary).get("transfer", {}).get("transfer_ticket", ""))
	c_t6.disconnect_from_city()
	_force_kill(oak_p3)
	_assert(_wait_city_unavailable(gw_port, "shard_01", "oakland", "DISCONNECTED"), "Oakland kill mid-transfer undetected.")

	_assert(c_chi.connect_to_city("127.0.0.1", chi_port, 4000).get("ok", false), "Connect to Chicago after Oakland crash failed.")
	var chi_after_oak_crash := c_chi.enter_city(src_crash_ticket)
	_assert(chi_after_oak_crash.get("ok", false), "Chicago OS process must complete transfer after Oakland OS crash: %s" % chi_after_oak_crash.get("error", ""))

	var oak_p4 := _spawn_city(logs_dir, ctrl_dir, "shard_01", "oakland", oak_port, gw_port, secret_file, "boot4")
	_assert(_wait_city_online(gw_port, "shard_01", "oakland", oak_p4), "Oakland restart after source crash failed.")

	# T7. Gateway OS restarts while BOTH cities keep running AND during an in-flight Chicago -> Oakland transfer!
	var xfer_gw_restart := c_chi.transfer_city(char_id, "oakland")
	_assert(xfer_gw_restart.get("ok", false), "Chicago->Oakland transfer before Gateway OS restart failed: %s" % xfer_gw_restart.get("error", ""))
	var restart_ticket := String((xfer_gw_restart.get("data", {}) as Dictionary).get("transfer", {}).get("transfer_ticket", ""))
	c_chi.disconnect_from_city()

	var gw_exit1 := _stop_graceful(gw_p)
	_assert(gw_exit1 == 0, "Graceful Gateway shutdown before restart expected exit 0, got %d" % gw_exit1)
	_assert(_read_text_safe(String(gw_p["log_file"])).find("GATEWAY_STOPPED clean=true") != -1, "Expected GATEWAY_STOPPED clean=true in Gateway log.")

	var gw_p2 := _spawn_gateway(logs_dir, ctrl_dir, db_dir, secret_file, gw_port, "main2", [
		"--gateway-city-timeout=6",
		"--gateway-ticket-ttl=15",
		"--gateway-lease-ttl=20"
	])
	_assert(_wait_gateway_ready(gw_p2), "Restarted OS Gateway failed ready.")
	# Both running Oakland & Chicago OS processes must auto-reconnect without restarting either city!
	_assert(_wait_city_online(gw_port, "shard_01", "oakland", oak_p4, 10000), "Running Oakland OS failed auto-reconnecting to restarted Gateway.")
	_assert(_wait_city_online(gw_port, "shard_01", "chicago", chi_p3, 10000), "Running Chicago OS failed auto-reconnecting to restarted Gateway.")

	_assert(c_oak.connect_to_city("127.0.0.1", oak_port, 4000).get("ok", false), "Connect to Oakland post-Gateway-restart failed.")
	var post_gw_oak := c_oak.enter_city(restart_ticket)
	_assert(post_gw_oak.get("ok", false), "In-flight transfer must complete into OS Oakland after Gateway OS restart: %s" % post_gw_oak.get("error", ""))
	_assert(c_oak.leave_city(char_id).get("ok", false), "Post-Gateway-restart leave failed.")
	c_oak.disconnect_from_city()
	lobby.disconnect_from_gateway()

	# Cleanly shut down primary cluster & verify reconnect log markers + clean exits
	_assert(_stop_graceful(chi_p3) == 0, "Chicago main cluster graceful stop failed.")
	_assert(_stop_graceful(oak_p4) == 0, "Oakland main cluster graceful stop failed.")
	_assert(_stop_graceful(gw_p2) == 0, "Gateway main cluster graceful stop failed.")
	_assert(_read_text_safe(String(oak_p4["log_file"])).find("CITY_RECONNECTED") != -1, "Expected CITY_RECONNECTED in Oakland log.")
	_assert(_read_text_safe(String(chi_p3["log_file"])).find("CITY_RECONNECTED") != -1, "Expected CITY_RECONNECTED in Chicago log.")

	# T8. Short-TTL OS checks: (a) Expired transfer ticket auto-recovery & (b) Stale city registration != ONLINE
	var gw_s_port := _pick_free_port(19000)
	var oak_s_port := _pick_free_port(19040)
	var chi_s_port := _pick_free_port(19060)
	var gw_short := _spawn_gateway(logs_dir, ctrl_dir, db2_dir, secret_file, gw_s_port, "short_ttl", [
		"--gateway-city-timeout=2",
		"--gateway-ticket-ttl=5",
		"--gateway-lease-ttl=10"
	])
	_assert(_wait_gateway_ready(gw_short), "Short-TTL OS Gateway failed ready.")
	var oak_short := _spawn_city(logs_dir, ctrl_dir, "shard_01", "oakland", oak_s_port, gw_s_port, secret_file, "short")
	var chi_short := _spawn_city(logs_dir, ctrl_dir, "shard_01", "chicago", chi_s_port, gw_s_port, secret_file, "short")
	_assert(_wait_city_online(gw_s_port, "shard_01", "oakland", oak_short), "Short-TTL Oakland ONLINE failed.")
	_assert(_wait_city_online(gw_s_port, "shard_01", "chicago", chi_short), "Short-TTL Chicago ONLINE failed.")

	var lobby_s := GatewayLobbyClient.new()
	_assert(lobby_s.connect_to_gateway("127.0.0.1", gw_s_port, 4000).get("ok", false), "Short-TTL lobby connect failed.")
	_assert(lobby_s.register("ExpUser1", "ExpPass!1929").get("ok", false), "Short-TTL register failed.")
	_assert(lobby_s.login("ExpUser1", "ExpPass!1929").get("ok", false), "Short-TTL login failed.")
	var exp_char_id := int(lobby_s.create_character("Exp_Ed", "shard_01", "oakland")["data"]["character"]["id"])
	var c_exp := CityEntryClient.new()
	_assert(_spawn_client_into_city(lobby_s, c_exp, exp_char_id, "shard_01", "oakland").get("ok", false), "Short-TTL spawn failed.")
	var xfer_exp := c_exp.transfer_city(exp_char_id, "chicago")
	_assert(xfer_exp.get("ok", false), "Short-TTL transfer failed.")
	c_exp.disconnect_from_city()

	# Wait for 5s ticket TTL + 2s Gateway sweep tick so OS Gateway cleans expired transferring lease
	var exp_recovered := false
	var exp_deadline := Time.get_ticks_msec() + 9500
	while Time.get_ticks_msec() < exp_deadline:
		OS.delay_msec(400)
		var retry_jt := lobby_s.request_join_ticket(exp_char_id, "shard_01", "oakland")
		if retry_jt.get("ok", false):
			exp_recovered = true
			break
	_assert(exp_recovered, "Expired transfer ticket must be cleaned by OS Gateway keeping character recoverable in oakland.")

	# Stale city check: register shard_02/oakland over TCP cleanly, then stop heartbeating -> transitions STALE != ONLINE
	var stale_peer := CityGatewayClient.new()
	stale_peer.set_internal_secret(secret_val)
	_assert(stale_peer.connect_to_gateway("127.0.0.1", gw_s_port, 3000).get("ok", false), "Stale peer TCP connect failed.")
	var reg_stale := stale_peer.register_city_node("shard_02", "oakland", "127.0.0.1", _pick_free_port(19100), 100, "silent_oak_s2")
	_assert(reg_stale.get("ok", false), "Stale test city registration failed.")
	OS.delay_msec(3100) # > 2s timeout without heartbeats
	_assert(_wait_city_unavailable(gw_s_port, "shard_02", "oakland", "STALE", 3000), "Silent city without heartbeats must become STALE and unavailable.")
	var s2_char_id := int(lobby_s.create_character("StaleCityTest", "shard_02", "oakland")["data"]["character"]["id"])
	var stale_jt := lobby_s.request_join_ticket(s2_char_id, "shard_02", "oakland")
	_assert(not stale_jt.get("ok", true) and String(stale_jt.get("code", "")) == "ERR_CITY_UNAVAILABLE", "STALE city must not receive join tickets.")
	stale_peer.disconnect_from_gateway()
	lobby_s.disconnect_from_gateway()

	# Shutdown short-TTL cluster & guarantee ZERO orphaned child processes
	_assert(_stop_graceful(chi_short) == 0, "Short-TTL Chicago stop failed.")
	_assert(_stop_graceful(oak_short) == 0, "Short-TTL Oakland stop failed.")
	_assert(_stop_graceful(gw_short) == 0, "Short-TTL Gateway stop failed.")

	_cleanup_all_processes()
	_cleanup_tree(test_dir)

	if _failures.is_empty():
		print("STAGE 3 CHECKPOINT 8 MULTIPROCESS INTEGRATION TEST PASSED.")
		quit(0)
	else:
		printerr("STAGE 3 CHECKPOINT 8 MULTIPROCESS INTEGRATION TEST FAILED (%d failures)." % _failures.size())
		quit(1)
