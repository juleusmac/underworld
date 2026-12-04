extends SceneTree
## Automated verification for Checkpoint 8 city CLI configuration, secret resolution,
## invalid arg rejection, and standalone gateway/city process --quit-after-ready handshakes.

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


func _pick_free_port(start_port: int = 18600) -> int:
	for port: int in range(start_port, start_port + 100):
		var probe := TCPServer.new()
		if probe.listen(port, "127.0.0.1") == OK:
			probe.stop()
			return port
	return start_port


func _wait_for_file(path: String, timeout_ms: int = 8000) -> String:
	var deadline := Time.get_ticks_msec() + timeout_ms
	while Time.get_ticks_msec() < deadline:
		if FileAccess.file_exists(path):
			var f := FileAccess.open(path, FileAccess.READ)
			if f != null:
				var text := f.get_as_text()
				f.close()
				return text
		OS.delay_msec(25)
	return ""


func _wait_for_log_marker(log_path: String, marker: String, pid: int, timeout_ms: int = 10000) -> bool:
	var deadline := Time.get_ticks_msec() + timeout_ms
	while Time.get_ticks_msec() < deadline:
		if FileAccess.file_exists(log_path):
			var f := FileAccess.open(log_path, FileAccess.READ)
			if f != null:
				var txt := f.get_as_text()
				f.close()
				if txt.find(marker) != -1:
					return true
		if pid > 0 and not OS.is_process_running(pid):
			return false
		OS.delay_msec(25)
	return false


func _stop_or_kill(pid: int, shutdown_file: String, log_path: String = "", marker: String = "") -> int:
	if pid <= 0 or not OS.is_process_running(pid):
		return 0
	var f := FileAccess.open(shutdown_file, FileAccess.WRITE)
	if f != null:
		f.store_string("stop\n")
		f.close()
	var deadline := Time.get_ticks_msec() + 6000
	while Time.get_ticks_msec() < deadline:
		if not OS.is_process_running(pid):
			if not marker.is_empty():
				_wait_for_log_marker(log_path, marker, -1, 1000)
			return OS.get_process_exit_code(pid)
		OS.delay_msec(25)
	OS.kill(pid)
	return -1


func _run() -> void:
	print("=== Stage 3 Checkpoint 8: City CLI Config & Process Entrypoint Test ===")
	var test_dir := OS.get_user_data_dir().path_join("test_stage3_cp8_cli_%d" % int(Time.get_unix_time_from_system()))
	var db_dir := test_dir.path_join("db")
	var logs_dir := test_dir.path_join("logs")
	_cleanup_tree(test_dir)
	DirAccess.make_dir_recursive_absolute(db_dir)
	DirAccess.make_dir_recursive_absolute(logs_dir)

	# 1. CityConfig validation & secret file resolution (never hardcoding secrets in client defaults).
	var secret_path := test_dir.path_join("dev_secret.txt")
	var sf := FileAccess.open(secret_path, FileAccess.WRITE)
	_assert(sf != null, "Failed creating temp secret file.")
	if sf != null:
		sf.store_string("cp8_secret_file_token_1929\n")
		sf.close()

	var oak_cfg := CityConfig.from_cmdline_args(PackedStringArray([
		"--shard-id=shard_01",
		"--city-id=oakland",
		"--city-secret-file=%s" % secret_path
	]))
	_assert(oak_cfg.validate().get("ok", false), "Valid Oakland CityConfig failed.")
	_assert(oak_cfg.listen_port == 7110, "Default Oakland port must be 7110.")
	_assert(oak_cfg.internal_secret == "cp8_secret_file_token_1929", "Secret file resolution failed.")
	var pub_sum := JSON.stringify(oak_cfg.get_public_summary())
	_assert(pub_sum.find("cp8_secret_file_token_1929") == -1, "Public city summary must never expose internal_secret.")

	var chi_cfg := CityConfig.from_cmdline_args(PackedStringArray(["--shard-id=shard_02", "--city-id=chicago"]))
	_assert(chi_cfg.validate().get("ok", false) and chi_cfg.listen_port == 7120, "Default Chicago port must be 7120.")

	var bad_shard_cfg := CityConfig.from_cmdline_args(PackedStringArray(["--shard-id=oakland_only", "--city-id=oakland"]))
	_assert(not bad_shard_cfg.validate().get("ok", true) and String(bad_shard_cfg.validate()["code"]) == "ERR_INVALID_SHARD", "Invalid shard_id must fail validation.")

	var bad_city_cfg := CityConfig.from_cmdline_args(PackedStringArray(["--shard-id=shard_01", "--city-id=detroit"]))
	_assert(not bad_city_cfg.validate().get("ok", true) and String(bad_city_cfg.validate()["code"]) == "ERR_INVALID_CITY", "Invalid city_id must fail validation.")

	# 2. Invalid CLI rejection via real OS process invocation.
	var godot_exe := OS.get_executable_path()
	var project_root := ProjectSettings.globalize_path("res://")

	var out_bad_shard := []
	var code_bad_shard := OS.execute(
		godot_exe,
		["--headless", "--path", project_root, "--script", "res://scripts/server/city/city_main.gd", "--", "--shard-id=bad_shard", "--city-id=oakland"],
		out_bad_shard,
		true
	)
	_assert(code_bad_shard != 0 and "\n".join(out_bad_shard).find("CITY_CONFIG_INVALID") != -1, "CLI must reject invalid shard cleanly.")

	var out_bad_city := []
	var code_bad_city := OS.execute(
		godot_exe,
		["--headless", "--path", project_root, "--script", "res://scripts/server/city/city_main.gd", "--", "--shard-id=shard_01", "--city-id=nyc"],
		out_bad_city,
		true
	)
	_assert(code_bad_city != 0 and "\n".join(out_bad_city).find("CITY_CONFIG_INVALID") != -1, "CLI must reject invalid city cleanly.")

	# 3. Real OS Gateway process + Oakland & Chicago CLI --quit-after-ready registration smoke test.
	var gw_port := _pick_free_port(18600)
	var oak_port := _pick_free_port(18640)
	var chi_port := _pick_free_port(18660)
	var gw_log := logs_dir.path_join("gateway.log")
	var gw_stop := test_dir.path_join("gw.stop")

	var gw_pid := OS.create_process(
		godot_exe,
		[
			"--headless",
			"--log-file", gw_log,
			"--path", project_root,
			"--script", "res://scripts/server/gateway/gateway_main.gd",
			"--",
			"--gateway-db-dir=%s" % db_dir,
			"--gateway-port=%d" % gw_port,
			"--gateway-secret-file=%s" % secret_path,
			"--gateway-pbkdf2-iters=1000",
			"--gateway-no-shutdown-backup",
			"--shutdown-file=%s" % gw_stop
		]
	)
	_assert(gw_pid > 0, "Failed spawning OS Gateway process.")
	if gw_pid > 0:
		_assert(_wait_for_log_marker(gw_log, "GATEWAY_READY", gw_pid, 12000), "Gateway CLI process did not report GATEWAY_READY.")

		var oak_out := []
		var oak_code := OS.execute(
			godot_exe,
			[
				"--headless", "--path", project_root, "--script", "res://scripts/server/city/city_main.gd", "--",
				"--shard-id=shard_01", "--city-id=oakland", "--city-port=%d" % oak_port,
				"--gateway-port=%d" % gw_port, "--city-secret-file=%s" % secret_path, "--quit-after-ready"
			],
			oak_out,
			true
		)
		var oak_txt := "\n".join(oak_out)
		_assert(oak_code == 0 and oak_txt.find("CITY_READY") != -1 and oak_txt.find("CITY_STOPPED") != -1, "Oakland CLI --quit-after-ready failed: %s" % oak_txt)

		var chi_out := []
		var chi_code := OS.execute(
			godot_exe,
			[
				"--headless", "--path", project_root, "--script", "res://scripts/server/city/city_main.gd", "--",
				"--shard-id=shard_01", "--city-id=chicago", "--city-port=%d" % chi_port,
				"--gateway-port=%d" % gw_port, "--city-secret-file=%s" % secret_path, "--quit-after-ready"
			],
			chi_out,
			true
		)
		var chi_txt := "\n".join(chi_out)
		_assert(chi_code == 0 and chi_txt.find("CITY_READY") != -1 and chi_txt.find("CITY_STOPPED") != -1, "Chicago CLI --quit-after-ready failed: %s" % chi_txt)

		var gw_exit := _stop_or_kill(gw_pid, gw_stop, gw_log, "GATEWAY_STOPPED clean=true")
		_assert(gw_exit == 0, "Gateway graceful --shutdown-file exit expected 0, got %d" % gw_exit)
		_assert(not OS.is_process_running(gw_pid), "Gateway child process must not remain running.")

	_cleanup_tree(test_dir)

	if _failures.is_empty():
		print("STAGE 3 CHECKPOINT 8 CITY CLI & CONFIG TEST PASSED.")
		quit(0)
	else:
		printerr("STAGE 3 CHECKPOINT 8 CITY CLI & CONFIG TEST FAILED (%d failures)." % _failures.size())
		quit(1)
