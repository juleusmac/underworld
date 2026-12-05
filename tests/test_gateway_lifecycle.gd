extends SceneTree
## Verification tests for Stage 3 Checkpoint 2: Gateway startup, readiness, health reporting, instance locks, and shutdown.

var _failures: Array[String] = []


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


func _pick_free_port(start_port: int = 17100) -> int:
	for port: int in range(start_port, start_port + 50):
		var probe := TCPServer.new()
		if probe.listen(port, "127.0.0.1") == OK:
			probe.stop()
			return port
	return start_port


func _tcp_health_ping(host: String, port: int, gw: GatewayServer) -> Dictionary:
	var client := StreamPeerTCP.new()
	var err := client.connect_to_host(host, port)
	if err != OK:
		return {"ok": false, "error": "connect_to_host failed: %d" % err}

	var deadline_ms := Time.get_ticks_msec() + 2000
	while Time.get_ticks_msec() < deadline_ms:
		gw.poll_network()
		client.poll()
		if client.get_status() == StreamPeerTCP.STATUS_CONNECTED:
			break
		OS.delay_msec(5)

	if client.get_status() != StreamPeerTCP.STATUS_CONNECTED:
		return {"ok": false, "error": "TCP client failed to connect."}

	var req := GatewayProtocol.make_request(GatewayProtocol.MSG_HEALTH_PING)
	var send_err := GatewayTcpCodec.send_envelope(client, req)
	if send_err != OK:
		client.disconnect_from_host()
		return {"ok": false, "error": "send_envelope failed: %d" % send_err}

	var recv_buf := PackedByteArray()
	deadline_ms = Time.get_ticks_msec() + 2000
	while Time.get_ticks_msec() < deadline_ms:
		gw.poll_network()
		var drain := GatewayTcpCodec.drain_incoming_envelopes(client, recv_buf)
		recv_buf = drain["buffer"]
		var envs: Array = drain["envelopes"]
		if not envs.is_empty():
			client.disconnect_from_host()
			return envs[0] as Dictionary
		if drain.get("disconnected", false):
			break
		OS.delay_msec(5)

	client.disconnect_from_host()
	return {"ok": false, "error": "Timed out waiting for TCP health_ping response."}


func _run() -> void:
	print("=== Stage 3 Checkpoint 2: Gateway Startup & Health Test ===")
	var test_dir := OS.get_user_data_dir().path_join("test_stage3_cp2_gateway_%d" % int(Time.get_unix_time_from_system()))
	_cleanup_tree(test_dir)

	# 0. Compile-time constant parity with service & city configs (no cross-class const dependency).
	_assert(GatewayConfig.DEFAULT_PBKDF2_ITERATIONS == GatewayAuthService.DEFAULT_PBKDF2_ITERATIONS, "GatewayConfig.DEFAULT_PBKDF2_ITERATIONS mismatch")
	_assert(GatewayConfig.DEFAULT_JOIN_TICKET_TTL_SEC == GatewaySessionService.DEFAULT_TICKET_TTL_SECONDS, "GatewayConfig.DEFAULT_JOIN_TICKET_TTL_SEC mismatch")
	_assert(GatewayConfig.DEFAULT_SESSION_LEASE_TTL_SEC == GatewaySessionService.DEFAULT_LEASE_TTL_SECONDS, "GatewayConfig.DEFAULT_SESSION_LEASE_TTL_SEC mismatch")
	_assert(CityConfig.DEFAULT_GATEWAY_HOST == GatewayConfig.DEFAULT_LISTEN_HOST, "CityConfig.DEFAULT_GATEWAY_HOST mismatch")
	_assert(CityConfig.DEFAULT_GATEWAY_PORT == GatewayConfig.DEFAULT_LISTEN_PORT, "CityConfig.DEFAULT_GATEWAY_PORT mismatch")

	# 1. Config validation guardrails.
	var bad_cfg := GatewayConfig.new()
	bad_cfg.db_dir = "res://bad_gateway_dir"
	_assert(not bad_cfg.validate().get("ok", true), "res:// db_dir must fail config validation.")

	var bad_od := GatewayConfig.new()
	bad_od.db_dir = "C:/Users/example/OneDrive/Desktop/bad_db"
	_assert(not bad_od.validate().get("ok", true), "OneDrive db_dir must fail config validation.")

	var bad_port := GatewayConfig.new()
	bad_port.db_dir = test_dir
	bad_port.listen_port = 70000
	_assert(not bad_port.validate().get("ok", true), "Port > 65535 must fail config validation.")

	# 2. Uninitialized Gateway must NEVER report ready and must reject health_ping.
	var gw := GatewayServer.new()
	_assert(not gw.is_ready() and gw.get_state() == GatewayServer.State.STOPPED, "New Gateway must start STOPPED and not ready.")
	var pre_health := gw.get_health_report()
	_assert(not pre_health.get("ready", true) and String(pre_health["state"]) == "STOPPED", "Health report before startup must show ready=false.")
	var pre_ping := gw.handle_request(GatewayProtocol.make_request(GatewayProtocol.MSG_HEALTH_PING))
	_assert(not pre_ping.get("ok", true) and String(pre_ping["code"]) == "ERR_GATEWAY_NOT_READY", "health_ping before startup must fail.")

	# 3. Startup failure cleanup check (port already occupied -> FAILED, lock released).
	var occupied_port := _pick_free_port(17100)
	var blocker := TCPServer.new()
	_assert(blocker.listen(occupied_port, "127.0.0.1") == OK, "Failed binding test port blocker.")
	var fail_cfg := GatewayConfig.new()
	fail_cfg.db_dir = test_dir
	fail_cfg.listen_port = occupied_port
	var port_fail := gw.startup(fail_cfg)
	_assert(not port_fail.get("ok", true) and String(port_fail.get("code", "")) == "ERR_LISTEN_FAILED", "Occupied port must fail Gateway startup cleanly.")
	_assert(not gw.is_ready() and gw.get_state() == GatewayServer.State.FAILED, "Failed startup must leave Gateway in FAILED state.")
	_assert(not FileAccess.file_exists(test_dir.path_join(GatewayInstanceLock.LOCK_FILENAME)), "Failed startup must release gateway.lock.")
	blocker.stop()

	# 4. Successful Gateway startup, readiness report, and TCP health_ping.
	var port := _pick_free_port(17120)
	var cfg := GatewayConfig.new()
	cfg.db_dir = test_dir
	cfg.listen_port = port
	cfg.pbkdf2_iterations = 1000
	var start_res := gw.startup(cfg)
	_assert(start_res.get("ok", false), "Gateway startup failed: %s" % start_res.get("error", ""))
	_assert(gw.is_ready() and gw.get_state() == GatewayServer.State.READY, "Gateway must be READY after startup.")

	var health := gw.get_health_report()
	_assert(health.get("ready", false), "Health report must indicate ready=true.")
	_assert(String(health.get("sqlite_version", "")) == "3.51.0", "Expected SQLite 3.51.0.")
	_assert(int(health.get("schema_version", 0)) == 1, "Expected schema_version=1.")
	_assert(int(health.get("listen_port", 0)) == port, "Expected listen_port=%d." % port)

	var tcp_ping := _tcp_health_ping("127.0.0.1", port, gw)
	_assert(tcp_ping.get("ok", false), "TCP health_ping failed: %s" % tcp_ping.get("error", ""))
	_assert(bool(tcp_ping.get("data", {}).get("ready", false)), "TCP health_ping must report ready=true.")

	# 5. In-process duplicate Gateway instance prevention.
	var gw_dup := GatewayServer.new()
	var dup_cfg := GatewayConfig.new()
	dup_cfg.db_dir = test_dir
	dup_cfg.listen_port = _pick_free_port(17160)
	var dup_res := gw_dup.startup(dup_cfg)
	_assert(not dup_res.get("ok", true) and String(dup_res.get("code", "")) == "ERR_GATEWAY_LOCKED", "Second Gateway on same db_dir must fail with ERR_GATEWAY_LOCKED.")
	_assert(not gw_dup.is_ready(), "Blocked duplicate Gateway must not report ready.")

	# 6. Multi-process OS lock check: spawn real second Godot process claiming same db_dir -> must fail cleanly.
	var godot_exe := OS.get_executable_path()
	var project_root := ProjectSettings.globalize_path("res://")
	var proc_out := []
	var dup_proc_code := OS.execute(
		godot_exe,
		[
			"--headless",
			"--path", project_root,
			"--script", "res://scripts/server/gateway/gateway_main.gd",
			"--",
			"--gateway-db-dir=%s" % test_dir,
			"--gateway-port=%d" % _pick_free_port(17180),
			"--quit-after-ready"
		],
		proc_out,
		true
	)
	_assert(dup_proc_code != 0, "Second OS Gateway process on locked db_dir must exit non-zero (got %d)." % dup_proc_code)
	var dup_proc_text := "\n".join(proc_out)
	_assert(dup_proc_text.find("ERR_GATEWAY_LOCKED") != -1, "Second OS process must report ERR_GATEWAY_LOCKED, got: %s" % dup_proc_text)

	# 7. Graceful shutdown & clean restart + stale lock recovery.
	var shut_res := gw.shutdown()
	_assert(shut_res.get("ok", false) and shut_res.get("lock_released", false), "Gateway shutdown failed.")
	_assert(not gw.is_ready() and gw.get_state() == GatewayServer.State.STOPPED, "Gateway must be STOPPED after shutdown.")
	_assert(not FileAccess.file_exists(test_dir.path_join(GatewayInstanceLock.LOCK_FILENAME)), "gateway.lock must be removed on clean shutdown.")
	var post_ping := gw.handle_request(GatewayProtocol.make_request(GatewayProtocol.MSG_HEALTH_PING))
	_assert(not post_ping.get("ok", true) and String(post_ping["code"]) == "ERR_GATEWAY_NOT_READY", "Stopped Gateway must fail health_ping.")

	# Plant an orphaned stale lock with dead PID and verify clean restart recovers it.
	var stale_f := FileAccess.open(test_dir.path_join(GatewayInstanceLock.LOCK_FILENAME), FileAccess.WRITE)
	_assert(stale_f != null, "Failed planting stale lock file.")
	if stale_f != null:
		stale_f.store_string(JSON.stringify({"pid": 999999, "acquired_at": 1000}))
		stale_f.close()

	var gw_restart := GatewayServer.new()
	var restart_cfg := GatewayConfig.new()
	restart_cfg.db_dir = test_dir
	restart_cfg.listen_port = _pick_free_port(17200)
	var restart_res := gw_restart.startup(restart_cfg)
	_assert(restart_res.get("ok", false), "Restart after shutdown/stale lock failed: %s" % restart_res.get("error", ""))
	_assert(bool(restart_res.get("recovered_stale_lock", false)), "Expected stale lock recovery flag.")
	_assert(gw_restart.is_ready(), "Restarted Gateway must report ready.")
	_assert(gw_restart.shutdown().get("ok", false), "Restarted Gateway shutdown failed.")

	# 8. Real headless Gateway CLI process smoke check (--quit-after-ready).
	var cli_out := []
	var cli_code := OS.execute(
		godot_exe,
		[
			"--headless",
			"--path", project_root,
			"--script", "res://scripts/server/gateway/gateway_main.gd",
			"--",
			"--gateway-db-dir=%s" % test_dir,
			"--gateway-port=%d" % _pick_free_port(17220),
			"--gateway-no-shutdown-backup",
			"--quit-after-ready"
		],
		cli_out,
		true
	)
	var cli_text := "\n".join(cli_out)
	_assert(cli_code == 0, "gateway_main.gd --quit-after-ready failed (exit=%d): %s" % [cli_code, cli_text])
	_assert(cli_text.find("GATEWAY_READY") != -1 and cli_text.find("GATEWAY_STOPPED") != -1, "Expected GATEWAY_READY and GATEWAY_STOPPED logs.")

	_cleanup_tree(test_dir)

	if _failures.is_empty():
		print("STAGE 3 CHECKPOINT 2 GATEWAY LIFECYCLE TEST PASSED.")
		quit(0)
	else:
		printerr("STAGE 3 CHECKPOINT 2 GATEWAY LIFECYCLE TEST FAILED (%d failures)." % _failures.size())
		quit(1)
