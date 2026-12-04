extends SceneTree
## Verification test for Stage 2.3 serialized write queue, idempotency, backups, and corruption recovery.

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


func _run() -> void:
	print("=== Stage 2.3 Writer, Backup & Recovery Test ===")
	var test_dir := OS.get_user_data_dir().path_join("test_stage2_persistence_%d" % Time.get_unix_time_from_system())
	_cleanup_tree(test_dir)

	var gw := GatewayPersistence.new()
	var start_res := gw.startup(test_dir, SQLiteGatewayStore.SYNC_FULL, false)
	_assert(start_res.get("ok", false), "Startup failed: %s" % start_res.get("error", ""))
	_assert(int(start_res.get("schema_version", 0)) == 1, "Expected schema v1 on startup.")

	if gw.is_ready():
		# 1. Serialized FIFO queue ordering + synchronous execute_write.
		var order_log: Array[int] = []
		for i in range(1, 4):
			var seq := i
			gw.enqueue_write(
				"fifo_test_%d" % seq,
				func(store: SQLiteGatewayStore) -> Dictionary:
					var ok := store.execute(
						"INSERT INTO processed_requests (request_id, operation, result_json, created_at) VALUES (?, ?, ?, ?);",
						["manual_seq_%d" % seq, "fifo", "{}", Time.get_unix_time_from_system()]
					)
					return {"ok": ok, "seq": seq, "error": store.get_last_error()},
				func(res: Dictionary) -> void:
					if res.get("ok", false):
						order_log.append(int(res["seq"]))
			)

		_assert(gw.get_pending_write_count() == 3, "Expected 3 queued writes before drain.")
		var drained := gw.drain_queue()
		_assert(drained == 3, "Expected 3 drained writes, got %d" % drained)
		_assert(order_log == [1, 2, 3], "Expected strict FIFO order [1, 2, 3], got %s" % str(order_log))

		# 2. Nested re-entrancy protection + rollback safety.
		var nested_res := gw.execute_write("outer_tx", func(store: SQLiteGatewayStore) -> Dictionary:
			var inner_res := gw.execute_write("inner_tx", func(_s: SQLiteGatewayStore) -> Dictionary:
				return {"ok": true}
			)
			_assert(not inner_res.get("ok", true), "Nested write inside active tx must fail.")
			var ok := store.execute(
				"INSERT INTO accounts (username, username_norm, password_salt, password_hash, hash_iterations, status, created_at, updated_at) VALUES (?, ?, ?, ?, ?, 'active', 1, 1);",
				["TestUser1", "testuser1", "salt", "hash", 10000]
			)
			return {"ok": ok, "error": store.get_last_error()}
		)
		_assert(nested_res.get("ok", false), "Outer transaction should succeed after rejecting nested write.")

		# Failing transaction rolls back completely.
		var fail_tx := gw.execute_write("failing_tx", func(store: SQLiteGatewayStore) -> Dictionary:
			store.execute(
				"INSERT INTO accounts (username, username_norm, password_salt, password_hash, hash_iterations, status, created_at, updated_at) VALUES (?, ?, ?, ?, ?, 'active', 1, 1);",
				["ShouldRollback", "shouldrollback", "salt", "hash", 10000]
			)
			return {"ok": false, "error": "Simulated business validation failure."}
		)
		_assert(not fail_tx.get("ok", true), "Failing transaction must return ok=false.")
		var rb_q := gw.query_rows("SELECT id FROM accounts WHERE username_norm = ?;", ["shouldrollback"])
		_assert(rb_q["rows"].size() == 0, "Rolled-back account should not exist.")

		# 3. Idempotency check using request_id.
		var exec_state := {"count": 0}
		var req_id := "req_idempotent_account_2"
		var r1 := gw.execute_write("idemp_create", func(store: SQLiteGatewayStore) -> Dictionary:
			exec_state["count"] = int(exec_state["count"]) + 1
			var ok := store.execute(
				"INSERT INTO accounts (username, username_norm, password_salt, password_hash, hash_iterations, status, created_at, updated_at) VALUES (?, ?, ?, ?, ?, 'active', 2, 2);",
				["TestUser2", "testuser2", "salt", "hash", 10000]
			)
			return {"ok": ok, "created_username": "TestUser2", "error": store.get_last_error()}
		, req_id)
		var r2 := gw.execute_write("idemp_create", func(_store: SQLiteGatewayStore) -> Dictionary:
			exec_state["count"] = int(exec_state["count"]) + 1
			return {"ok": false, "error": "Should never execute callback twice for same request_id!"}
		, req_id)
		_assert(r1.get("ok", false) and not r1.get("idempotent_replay", false), "First idempotent write should run normally.")
		_assert(r2.get("ok", false) and r2.get("idempotent_replay", false), "Second call with same request_id must replay cached result.")
		_assert(String(r2.get("created_username", "")) == "TestUser2", "Replayed payload mismatch.")
		_assert(int(exec_state["count"]) == 1, "Idempotent callback must execute exactly once, executed %d times." % int(exec_state["count"]))

		# 4. Online backup creation, verification, and retention pruning.
		var b1 := gw.create_backup("snap1", 2)
		var b2 := gw.create_backup("snap2", 2)
		var b3 := gw.create_backup("snap3", 2)
		_assert(b1.get("ok", false) and b2.get("ok", false) and b3.get("ok", false), "Backups should succeed.")
		var backups := gw.list_backups()
		_assert(backups.size() == 2, "Expected backup retention to prune to 2 backups, got %d" % backups.size())

		# Non-existent backup restore safety check (must not silently create empty DB).
		var missing_restore := gw.restore_from_backup(test_dir.path_join("backups/does_not_exist.db"))
		_assert(not missing_restore.get("ok", true), "Restoring from missing backup path must fail.")

		var db_path := gw.get_db_path()
		var shut := gw.shutdown(true, 3)
		_assert(shut.get("ok", false), "Clean shutdown failed: %s" % shut.get("error", ""))

		# 5. Simulate database file corruption and verify detection + auto-recovery from latest valid backup.
		var corrupt_file := FileAccess.open(db_path, FileAccess.WRITE)
		_assert(corrupt_file != null, "Failed opening DB file for corruption simulation.")
		if corrupt_file != null:
			corrupt_file.store_string("CORRUPTED_NON_SQLITE_BYTES_FOR_RECOVERY_TEST_1234567890")
			corrupt_file.close()

		var gw_no_recover := GatewayPersistence.new()
		var fail_start := gw_no_recover.startup(test_dir, SQLiteGatewayStore.SYNC_FULL, false)
		_assert(not fail_start.get("ok", true) and fail_start.get("corrupted", false), "Startup must detect corrupt DB and refuse to serve it.")

		var gw_recover := GatewayPersistence.new()
		var rec_start := gw_recover.startup(test_dir, SQLiteGatewayStore.SYNC_FULL, true)
		_assert(rec_start.get("ok", false), "Auto-recovery startup failed: %s" % rec_start.get("error", ""))
		_assert(rec_start.get("recovered_from_backup", false), "Expected recovered_from_backup=true.")

		var restored_accounts := gw_recover.query_rows("SELECT username_norm FROM accounts ORDER BY id ASC;")
		_assert(restored_accounts["ok"], "Query after recovery failed.")
		_assert(restored_accounts["rows"].size() == 2, "Expected 2 accounts restored from backup, got %d" % restored_accounts["rows"].size())
		_assert(gw_recover.shutdown(false).get("ok", false), "Shutdown after recovery failed.")

	_cleanup_tree(test_dir)

	if _failures.is_empty():
		print("STAGE 2.3 WRITER, BACKUP & RECOVERY TEST PASSED.")
		quit(0)
	else:
		printerr("STAGE 2.3 WRITER, BACKUP & RECOVERY TEST FAILED (%d failures)." % _failures.size())
		quit(1)
