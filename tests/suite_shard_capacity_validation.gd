extends SceneTree
## Checkpoint 8 Controlled Capacity Validation Suite:
##   Part A: Real separate OS processes (Gateway + Oakland + Chicago) handling 10 concurrent TCP clients + transfers.
##   Part B: Controlled 100-session shard capacity enforcement (55 Oakland + 45 Chicago = 100 on shard_01)
##           measuring Gateway SQLite transaction latency & static memory without claiming full 100-bot soak.

var _failures: Array[String] = []
var _tracked_pids: Array[Dictionary] = []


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


func _pick_free_port(start_port: int = 19200) -> int:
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


func _cleanup_procs() -> void:
	for entry: Dictionary in _tracked_pids.duplicate():
		var pid := int(entry.get("pid", -1))
		if pid > 0 and OS.is_process_running(pid):
			var stop_path := String(entry.get("stop", ""))
			if not stop_path.is_empty():
				_write_file(stop_path, "stop\n")
			var deadline := Time.get_ticks_msec() + 4000
			while OS.is_process_running(pid) and Time.get_ticks_msec() < deadline:
				OS.delay_msec(25)
			if OS.is_process_running(pid):
				OS.kill(pid)
	_tracked_pids.clear()


func _percentile(sorted_vals: Array[float], p: float) -> float:
	if sorted_vals.is_empty():
		return 0.0
	var idx := clampi(int(ceil(p * float(sorted_vals.size()))) - 1, 0, sorted_vals.size() - 1)
	return sorted_vals[idx]


func _run_real_10_client_os_burst(base_dir: String) -> Dictionary:
	var db_dir := base_dir.path_join("real_db")
	var logs_dir := base_dir.path_join("real_logs")
	DirAccess.make_dir_recursive_absolute(db_dir)
	DirAccess.make_dir_recursive_absolute(logs_dir)

	var secret_file := base_dir.path_join("cap_secret.txt")
	_write_file(secret_file, "cp8_capacity_secret_1929\n")

	var gw_port := _pick_free_port(19200)
	var oak_port := _pick_free_port(19240)
	var chi_port := _pick_free_port(19260)
	var godot_exe := OS.get_executable_path()
	var root := ProjectSettings.globalize_path("res://")

	var gw_stop := base_dir.path_join("gw.stop")
	var oak_stop := base_dir.path_join("oak.stop")
	var chi_stop := base_dir.path_join("chi.stop")

	var gw_pid := OS.create_process(godot_exe, PackedStringArray([
		"--headless", "--log-file", logs_dir.path_join("gw.log"), "--path", root,
		"--script", "res://scripts/server/gateway/gateway_main.gd", "--",
		"--gateway-db-dir=%s" % db_dir, "--gateway-port=%d" % gw_port,
		"--gateway-secret-file=%s" % secret_file, "--gateway-pbkdf2-iters=1000",
		"--gateway-no-shutdown-backup", "--shutdown-file=%s" % gw_stop
	]))
	if gw_pid > 0:
		_tracked_pids.append({"pid": gw_pid, "stop": gw_stop})

	var gw_ready := false
	var deadline := Time.get_ticks_msec() + 12000
	while Time.get_ticks_msec() < deadline and gw_pid > 0 and OS.is_process_running(gw_pid):
		var c := GatewayTcpClient.new()
		if c.connect_to_gateway("127.0.0.1", gw_port, 250).get("ok", false):
			if c.health_ping().get("ok", false):
				c.disconnect_from_gateway()
				gw_ready = true
				break
			c.disconnect_from_gateway()
		OS.delay_msec(40)
	_assert(gw_ready, "Capacity Part A OS Gateway failed becoming ready.")

	var oak_pid := OS.create_process(godot_exe, PackedStringArray([
		"--headless", "--log-file", logs_dir.path_join("oak.log"), "--path", root,
		"--script", "res://scripts/server/city/city_main.gd", "--",
		"--shard-id=shard_01", "--city-id=oakland", "--city-port=%d" % oak_port,
		"--gateway-port=%d" % gw_port, "--city-secret-file=%s" % secret_file,
		"--shutdown-file=%s" % oak_stop
	]))
	if oak_pid > 0:
		_tracked_pids.append({"pid": oak_pid, "stop": oak_stop})

	var chi_pid := OS.create_process(godot_exe, PackedStringArray([
		"--headless", "--log-file", logs_dir.path_join("chi.log"), "--path", root,
		"--script", "res://scripts/server/city/city_main.gd", "--",
		"--shard-id=shard_01", "--city-id=chicago", "--city-port=%d" % chi_port,
		"--gateway-port=%d" % gw_port, "--city-secret-file=%s" % secret_file,
		"--shutdown-file=%s" % chi_stop
	]))
	if chi_pid > 0:
		_tracked_pids.append({"pid": chi_pid, "stop": chi_stop})

	var cities_ready := false
	deadline = Time.get_ticks_msec() + 12000
	while Time.get_ticks_msec() < deadline:
		var qc := GatewayTcpClient.new()
		if qc.connect_to_gateway("127.0.0.1", gw_port, 300).get("ok", false):
			var ls := qc.list_shards()
			qc.disconnect_from_gateway()
			if ls.get("ok", false) and int(ls["data"]["shards"][0].get("online_cities", 0)) == 2:
				cities_ready = true
				break
		OS.delay_msec(50)
	_assert(cities_ready, "Capacity Part A OS Oakland/Chicago failed becoming ONLINE.")

	var t_start_us := Time.get_ticks_usec()
	var errors := 0
	var lobbies: Array[GatewayLobbyClient] = []
	var city_clients: Array[CityEntryClient] = []
	var char_ids: Array[int] = []
	var home_cities: Array[String] = []

	for i: int in range(10):
		var start_city := "oakland" if i < 6 else "chicago"
		var l := GatewayLobbyClient.new()
		if not l.connect_to_gateway("127.0.0.1", gw_port, 4000).get("ok", false):
			errors += 1
		if not l.register("BurstUser_%d" % i, "BurstPass!%d" % i).get("ok", false):
			errors += 1
		if not l.login("BurstUser_%d" % i, "BurstPass!%d" % i).get("ok", false):
			errors += 1
		var c_res := l.create_character("BurstChar_%d" % i, "shard_01", start_city)
		var cid := int(c_res.get("data", {}).get("character", {}).get("id", 0))
		if cid <= 0:
			errors += 1
		var jt := l.request_join_ticket(cid, "shard_01", start_city)
		if not jt.get("ok", false):
			errors += 1
		var ec := CityEntryClient.new()
		var d: Dictionary = jt.get("data", {})
		if not ec.connect_to_city(String(d.get("city_host", "127.0.0.1")), int(d.get("city_port", oak_port)), 4000).get("ok", false):
			errors += 1
		if not ec.enter_city(String(d.get("join_ticket", ""))).get("ok", false):
			errors += 1
		lobbies.append(l)
		city_clients.append(ec)
		char_ids.append(cid)
		home_cities.append(start_city)

	# Confirm Gateway sees 10 active sessions across shard_01 (6 Oakland + 4 Chicago)
	var pop_check := GatewayTcpClient.new()
	_assert(pop_check.connect_to_gateway("127.0.0.1", gw_port, 2000).get("ok", false), "Pop check connect failed.")
	var pop_shards := pop_check.list_shards()
	pop_check.disconnect_from_gateway()
	_assert(int(pop_shards["data"]["shards"][0]["active_players"]) == 10, "Expected 10 simultaneous live TCP sessions on shard_01.")

	# Execute 5 live OS cross-city transfers (3 Oakland->Chicago + 2 Chicago->Oakland)
	for i: int in [0, 1, 2, 6, 7]:
		var target_city := "chicago" if home_cities[i] == "oakland" else "oakland"
		var xfer := city_clients[i].transfer_city(char_ids[i], target_city)
		if not xfer.get("ok", false):
			errors += 1
			continue
		var xd: Dictionary = xfer["data"]["transfer"]
		city_clients[i].disconnect_from_city()
		if not city_clients[i].connect_to_city(String(xd["destination_host"]), int(xd["destination_port"]), 4000).get("ok", false):
			errors += 1
			continue
		if not city_clients[i].enter_city(String(xd["transfer_ticket"])).get("ok", false):
			errors += 1

	# Clean leaves
	for i: int in range(10):
		if not city_clients[i].leave_city(char_ids[i]).get("ok", false):
			errors += 1
		city_clients[i].disconnect_from_city()
		lobbies[i].disconnect_from_gateway()

	var elapsed_ms := float(Time.get_ticks_usec() - t_start_us) / 1000.0
	_assert(errors == 0, "Expected 0 errors across 10-client OS TCP burst (got %d)." % errors)
	_cleanup_procs()

	return {
		"concurrent_tcp_clients": 10,
		"transfers_completed": 5,
		"duration_ms": snappedf(elapsed_ms, 0.01),
		"errors": errors
	}


func _run_simulated_100_player_cap_benchmark(base_dir: String) -> Dictionary:
	var sim_db := base_dir.path_join("sim_100_db")
	DirAccess.make_dir_recursive_absolute(sim_db)

	var cfg := GatewayConfig.new()
	cfg.db_dir = sim_db
	cfg.enable_network = false
	cfg.synchronous_mode = SQLiteGatewayStore.SYNC_FULL
	cfg.pbkdf2_iterations = 1000
	cfg.session_lease_ttl_sec = 300
	cfg.join_ticket_ttl_sec = 60
	cfg.create_shutdown_backup = false

	var gw := GatewayServer.new()
	_assert(gw.startup(cfg).get("ok", false), "Sim Gateway startup failed.")

	var reg := gw.get_city_registry()
	var auth := gw.get_auth_service()
	var chars := gw.get_character_service()
	var sessions := gw.get_session_service()

	var t0 := int(Time.get_unix_time_from_system())
	_assert(reg.register_node(GatewayProtocol.build_register_city_payload("shard_01", "oakland", "127.0.0.1", 7110, 100, "cap_oak"), "p_oak", t0).get("ok", false), "Sim oak register failed.")
	_assert(reg.register_node(GatewayProtocol.build_register_city_payload("shard_01", "chicago", "127.0.0.1", 7120, 100, "cap_chi"), "p_chi", t0).get("ok", false), "Sim chi register failed.")
	_assert(reg.register_node(GatewayProtocol.build_register_city_payload("shard_02", "oakland", "127.0.0.1", 7210, 100, "cap_s2_oak"), "p_s2_oak", t0).get("ok", false), "Sim s2 register failed.")

	var mem_before := OS.get_static_memory_usage()
	var sim_start_us := Time.get_ticks_usec()
	var tx_latencies_ms: Array[float] = []
	var errors := 0

	var acct_ids: Array[int] = []
	var char_ids: Array[int] = []
	var char_cities: Array[String] = []
	var lease_ids: Array[String] = []

	# Seed 100 concurrent characters on shard_01 (55 Oakland + 45 Chicago) + overflow #101 + shard_02 #102
	for i: int in range(102):
		var target_shard := "shard_01" if i < 101 else "shard_02"
		var target_city := "oakland" if (i < 55 or i == 101) else "chicago"
		var r := auth.register_account("CapSim_%d" % i, "CapSimPass!%d" % i, t0)
		var aid := int(r.get("account_id", 0))
		var c := chars.create_character(aid, "SimPlayer_%d" % i, target_shard, target_city, {}, t0)
		var cid := int(c.get("character", {}).get("id", 0))
		if aid <= 0 or cid <= 0:
			errors += 1
		acct_ids.append(aid)
		char_ids.append(cid)
		char_cities.append(target_city)

	# Activate 100 simultaneous sessions on shard_01 (55 Oakland + 45 Chicago = 100) and record SQLite tx latency
	for i: int in range(100):
		var city := char_cities[i]
		var ts_op0 := Time.get_ticks_usec()
		var jt := sessions.request_join_ticket(acct_ids[i], char_ids[i], "shard_01", city, 60, t0)
		if not jt.get("ok", false):
			errors += 1
			continue
		var cl := sessions.claim_join_ticket(String(jt["join_ticket"]), "shard_01", city, 300, t0)
		if not cl.get("ok", false):
			errors += 1
			continue
		var lid := String(cl["lease_id"])
		var cp := chars.commit_character_checkpoint(char_ids[i], lid, city, {"pos_x": float(i), "pos_z": -float(i), "delta_cash_cents": 100, "ledger_reason": "cap_seed"}, t0, "cap_req_%d" % i)
		if not cp.get("ok", false):
			errors += 1
		var op_ms := float(Time.get_ticks_usec() - ts_op0) / 1000.0
		tx_latencies_ms.append(op_ms)
		lease_ids.append(lid)

	# Verify shard_01 population is 100 and player #101 is strictly rejected regardless of Oakland or Chicago!
	var pop_s1 := sessions.get_shard_population("shard_01", t0)
	_assert(int(pop_s1.get("active_count", 0)) == 100, "Expected exactly 100 concurrent active leases on shard_01.")

	var overflow_chi := sessions.request_join_ticket(acct_ids[100], char_ids[100], "shard_01", "chicago", 60, t0)
	_assert(not overflow_chi.get("ok", true) and String(overflow_chi.get("code", "")) == "ERR_SHARD_FULL", "101st session in shard_01/chicago must be rejected with ERR_SHARD_FULL.")

	# Also verify shard_02 remains completely available while shard_01 is at 100/100!
	var s2_join := sessions.request_join_ticket(acct_ids[101], char_ids[101], "shard_02", "oakland", 60, t0)
	_assert(s2_join.get("ok", false), "shard_02 must accept players even when shard_01 is at 100/100 cap.")

	# Release all 100 leases cleanly
	for i: int in range(100):
		var rel := sessions.release_lease(char_ids[i], lease_ids[i], {"pos_x": float(i) + 1.0}, t0, "cap_rel_%d" % i)
		if not rel.get("ok", false):
			errors += 1

	var queue_depth := gw._persistence.get_pending_write_count()
	var total_sim_ms := float(Time.get_ticks_usec() - sim_start_us) / 1000.0
	var mem_after := OS.get_static_memory_usage()
	var peak_mem := OS.get_static_memory_peak_usage()

	_assert(gw.shutdown().get("ok", false), "Sim Gateway shutdown failed.")
	_assert(errors == 0, "Expected 0 errors during 100-session capacity benchmark (got %d)." % errors)

	tx_latencies_ms.sort()
	var sum_ms := 0.0
	for v: float in tx_latencies_ms:
		sum_ms += v
	var avg_op_ms := sum_ms / maxf(1.0, float(tx_latencies_ms.size()))

	return {
		"simulated_concurrent_sessions": 100,
		"oakland_sessions": 55,
		"chicago_sessions": 45,
		"cap_enforced_at_101": not overflow_chi.get("ok", true),
		"total_duration_ms": snappedf(total_sim_ms, 0.01),
		"join_claim_checkpoint_avg_ms": snappedf(avg_op_ms, 0.001),
		"join_claim_checkpoint_p95_ms": snappedf(_percentile(tx_latencies_ms, 0.95), 0.001),
		"join_claim_checkpoint_max_ms": snappedf(tx_latencies_ms[tx_latencies_ms.size() - 1] if not tx_latencies_ms.is_empty() else 0.0, 0.001),
		"pending_write_queue_depth": queue_depth,
		"cpu_threads": OS.get_processor_count(),
		"static_memory_delta_kib": snappedf(float(mem_after - mem_before) / 1024.0, 0.1),
		"static_memory_peak_mib": snappedf(float(peak_mem) / (1024.0 * 1024.0), 0.01),
		"errors": errors
	}


func _run() -> void:
	print("=== Stage 3 Checkpoint 8: Controlled Capacity Validation ===")
	var base_dir := OS.get_user_data_dir().path_join("test_stage3_cp8_capacity_%d" % int(Time.get_unix_time_from_system()))
	_cleanup_tree(base_dir)
	DirAccess.make_dir_recursive_absolute(base_dir)

	var part_a := _run_real_10_client_os_burst(base_dir)
	var part_b := _run_simulated_100_player_cap_benchmark(base_dir)

	_cleanup_procs()
	_cleanup_tree(base_dir)

	print("CAPACITY_REPORT_PART_A_REAL_OS_TCP=%s" % JSON.stringify(part_a))
	print("CAPACITY_REPORT_PART_B_SIMULATED_100_CAP=%s" % JSON.stringify(part_b))
	print("CAPACITY_SCOPE_NOTE=Verified 100-session shard cap enforcement + WAL SYNC_FULL tx metrics across 100 simulated sessions AND 10 real OS-process TCP clients; not a 100-bot sustained production soak.")

	if _failures.is_empty():
		print("STAGE 3 CHECKPOINT 8 CAPACITY VALIDATION PASSED.")
		quit(0)
	else:
		printerr("STAGE 3 CHECKPOINT 8 CAPACITY VALIDATION FAILED (%d failures)." % _failures.size())
		quit(1)
