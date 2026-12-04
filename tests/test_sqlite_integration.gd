extends SceneTree
## Live Godot 4.7.2 verification test for Stage 2.1 SQLite integration and synchronous mode evaluation.

var _failures: Array[String] = []


func _init() -> void:
	call_deferred("_run")


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)
		printerr("FAIL: %s" % msg)


func _cleanup_test_dir(dir_path: String) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	dir.list_dir_begin()
	var fname := dir.get_next()
	while fname != "":
		if fname != "." and fname != "..":
			dir.remove(fname)
		fname = dir.get_next()
	dir.list_dir_end()
	DirAccess.remove_absolute(dir_path)


func _benchmark_writes(store: SQLiteGatewayStore, sync_mode: String, iterations: int) -> Dictionary:
	_assert(store.set_synchronous_mode(sync_mode), "Failed setting synchronous=%s: %s" % [sync_mode, store.get_last_error()])
	var sync_val := int(store.get_pragma_scalar("synchronous"))
	var start_us := Time.get_ticks_usec()
	for i in range(iterations):
		_assert(store.begin_immediate(), "Bench begin failed (%s #%d): %s" % [sync_mode, i, store.get_last_error()])
		_assert(
			store.execute("INSERT INTO bench_writes (seq, payload) VALUES (?, ?);", [i, "tx_%s_%d" % [sync_mode, i]]),
			"Bench insert failed (%s #%d): %s" % [sync_mode, i, store.get_last_error()]
		)
		_assert(store.commit(), "Bench commit failed (%s #%d): %s" % [sync_mode, i, store.get_last_error()])
	var elapsed_us := Time.get_ticks_usec() - start_us
	var total_ms := float(elapsed_us) / 1000.0
	var avg_ms := total_ms / float(iterations)
	return {
		"mode": sync_mode,
		"pragma_value": sync_val,
		"iterations": iterations,
		"total_ms": total_ms,
		"avg_ms": avg_ms
	}


func _run() -> void:
	print("=== Stage 2.1 SQLite Integration Test ===")

	# 1. Prove native GDExtension loads in Godot 4.7.2.
	_assert(ClassDB.class_exists(&"SQLite"), "SQLite GDExtension class missing from ClassDB.")
	if not _failures.is_empty():
		quit(1)
		return

	# 2. Verify non-OneDrive DB path guardrails.
	var default_dir := SQLiteGatewayStore.default_gateway_data_dir()
	print("Default Gateway Data Dir: %s" % default_dir)
	var default_check := SQLiteGatewayStore.is_path_allowed_for_db(default_dir.path_join("probe.db"))
	_assert(default_check.get("ok", false), "Default gateway data dir rejected: %s" % default_check.get("error", ""))

	var res_check := SQLiteGatewayStore.is_path_allowed_for_db("res://gateway.db")
	_assert(not res_check.get("ok", true), "res:// DB path should be rejected.")

	var onedrive_check := SQLiteGatewayStore.is_path_allowed_for_db("C:/Users/example/OneDrive/Desktop/bad.db")
	_assert(not onedrive_check.get("ok", true), "OneDrive DB path should be rejected.")

	# 3. Create & open test database outside OneDrive/project dir.
	var test_dir := OS.get_user_data_dir().path_join("test_stage2_sqlite_%d" % Time.get_unix_time_from_system())
	_cleanup_test_dir(test_dir)
	var db_path := test_dir.path_join("integration_test.db")
	print("Test DB Path: %s" % db_path)

	var store := SQLiteGatewayStore.new()
	_assert(store.open(db_path, SQLiteGatewayStore.SYNC_FULL), "Failed to open DB: %s" % store.get_last_error())
	if store.is_open():
		var sqlite_ver := store.get_sqlite_version()
		var journal_mode := String(store.get_pragma_scalar("journal_mode"))
		var foreign_keys := int(store.get_pragma_scalar("foreign_keys"))
		var sync_pragma := int(store.get_pragma_scalar("synchronous"))
		print("SQLite Version: %s | journal_mode=%s | foreign_keys=%d | synchronous=%d" % [sqlite_ver, journal_mode, foreign_keys, sync_pragma])

		_assert(sqlite_ver == "3.51.0", "Expected SQLite 3.51.0, got: %s" % sqlite_ver)
		_assert(journal_mode.to_lower() == "wal", "Expected WAL mode, got: %s" % journal_mode)
		_assert(foreign_keys == 1, "Expected foreign_keys=1, got: %d" % foreign_keys)
		_assert(sync_pragma == 2, "Expected synchronous=2 (FULL), got: %d" % sync_pragma)

		# 4. Schema creation, parameterized insertion (including SQL injection probe), and retrieval.
		_assert(
			store.execute("CREATE TABLE items (id INTEGER PRIMARY KEY AUTOINCREMENT, label TEXT NOT NULL UNIQUE, amount INTEGER NOT NULL);"),
			"Failed creating items table: %s" % store.get_last_error()
		)
		var probe_label := "O'Reilly'; DROP TABLE items; --"
		_assert(store.begin_immediate(), "Failed BEGIN IMMEDIATE: %s" % store.get_last_error())
		_assert(store.is_in_transaction(), "Expected active transaction after BEGIN IMMEDIATE.")
		_assert(
			store.execute("INSERT INTO items (label, amount) VALUES (?, ?);", [probe_label, 425]),
			"Failed parameterized insert: %s" % store.get_last_error()
		)
		_assert(store.commit(), "Failed COMMIT: %s" % store.get_last_error())
		_assert(not store.is_in_transaction(), "Expected autocommit restored after COMMIT.")

		var rows := store.query_rows("SELECT id, label, amount FROM items WHERE label = ?;", [probe_label])
		_assert(rows.size() == 1, "Expected 1 retrieved row, got %d" % rows.size())
		if rows.size() == 1:
			_assert(String(rows[0]["label"]) == probe_label, "Retrieved label mismatch.")
			_assert(int(rows[0]["amount"]) == 425, "Retrieved amount mismatch.")

		# 5. Transaction rollback test.
		_assert(store.begin_immediate(), "Failed BEGIN IMMEDIATE for rollback test: %s" % store.get_last_error())
		_assert(
			store.execute("INSERT INTO items (label, amount) VALUES (?, ?);", ["rolled_back_item", 999]),
			"Failed insert inside rollback test: %s" % store.get_last_error()
		)
		_assert(store.rollback(), "Failed ROLLBACK: %s" % store.get_last_error())
		_assert(not store.is_in_transaction(), "Expected autocommit restored after ROLLBACK.")

		var rb_rows := store.query_rows("SELECT id FROM items WHERE label = ?;", ["rolled_back_item"])
		_assert(rb_rows.size() == 0, "Rolled-back row must not exist, found %d" % rb_rows.size())

		# 6. Clean shutdown & reopen persistence check.
		_assert(store.close(), "Failed clean close: %s" % store.get_last_error())
		_assert(not store.is_open(), "Store still marked open after close().")

		var reopen_store := SQLiteGatewayStore.new()
		_assert(reopen_store.open(db_path, SQLiteGatewayStore.SYNC_FULL), "Failed reopen: %s" % reopen_store.get_last_error())
		var persisted := reopen_store.query_rows("SELECT id, label, amount FROM items;")
		_assert(persisted.size() == 1, "Expected 1 persisted row after reopen, got %d" % persisted.size())

		# 7. Benchmark synchronous=FULL vs synchronous=NORMAL across 100 individual WAL write transactions.
		_assert(
			reopen_store.execute("CREATE TABLE bench_writes (id INTEGER PRIMARY KEY AUTOINCREMENT, seq INTEGER NOT NULL, payload TEXT NOT NULL);"),
			"Failed creating bench_writes table: %s" % reopen_store.get_last_error()
		)
		var full_stats := _benchmark_writes(reopen_store, SQLiteGatewayStore.SYNC_FULL, 100)
		var normal_stats := _benchmark_writes(reopen_store, SQLiteGatewayStore.SYNC_NORMAL, 100)
		print("Benchmark WAL 100 committed writes (FULL, pragma=%d): total=%.2f ms, avg=%.3f ms/tx" % [
			full_stats["pragma_value"], full_stats["total_ms"], full_stats["avg_ms"]
		])
		print("Benchmark WAL 100 committed writes (NORMAL, pragma=%d): total=%.2f ms, avg=%.3f ms/tx" % [
			normal_stats["pragma_value"], normal_stats["total_ms"], normal_stats["avg_ms"]
		])

		_assert(reopen_store.close(), "Failed clean close after benchmark: %s" % reopen_store.get_last_error())

	_cleanup_test_dir(test_dir)

	if _failures.is_empty():
		print("STAGE 2.1 SQLITE INTEGRATION TEST PASSED.")
		quit(0)
	else:
		printerr("STAGE 2.1 SQLITE INTEGRATION TEST FAILED (%d failures)." % _failures.size())
		quit(1)
