extends SceneTree
## Verification test for Stage 2.2 schema migrations and rollback safety.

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


func _run() -> void:
	print("=== Stage 2.2 Schema Migrations Test ===")
	var test_dir := OS.get_user_data_dir().path_join("test_stage2_migrations_%d" % Time.get_unix_time_from_system())
	_cleanup_test_dir(test_dir)
	var db_path := test_dir.path_join("migrations_test.db")

	var store := SQLiteGatewayStore.new()
	_assert(store.open(db_path, SQLiteGatewayStore.SYNC_FULL), "Open DB failed: %s" % store.get_last_error())

	if store.is_open():
		var migrator := GatewayMigrations.new()

		# 1. Apply built-in initial schema migration.
		var res1 := migrator.apply_pending(store)
		_assert(res1.get("ok", false), "Initial migration failed: %s" % res1.get("error", ""))
		_assert(int(res1.get("applied_count", -1)) == 1, "Expected 1 migration applied.")
		_assert(int(res1.get("current_version", 0)) == 1, "Expected schema version 1.")

		# Verify expected tables exist.
		var expected_tables := [
			"schema_migrations",
			"accounts",
			"account_sessions",
			"characters",
			"character_city_states",
			"session_leases",
			"economy_ledger",
			"processed_requests"
		]
		for tname in expected_tables:
			var trows := store.query_rows("SELECT name FROM sqlite_master WHERE type='table' AND name=?;", [tname])
			_assert(trows.size() == 1, "Missing expected table: %s" % tname)

		# 2. Idempotency check: second run applies 0 migrations.
		var res2 := migrator.apply_pending(store)
		_assert(res2.get("ok", false), "Second migration pass failed: %s" % res2.get("error", ""))
		_assert(int(res2.get("applied_count", -1)) == 0, "Expected 0 migrations on idempotent rerun.")

		# 3. Failed migration rollback safety check: second statement fails -> first statement rolled back.
		var bad_migrations := GatewayMigrations.get_builtin_migrations()
		bad_migrations.append({
			"version": 2,
			"name": "002_bad_migration_test",
			"statements": [
				"CREATE TABLE temp_should_rollback (id INTEGER PRIMARY KEY);",
				"THIS IS INVALID SQL SYNTAX;"
			]
		})
		var bad_res := migrator.apply_pending(store, bad_migrations)
		_assert(not bad_res.get("ok", true), "Expected failing migration v2 to return ok=false.")
		_assert(not store.is_in_transaction(), "Expected autocommit restored after failed migration rollback.")
		_assert(migrator.get_current_version(store) == 1, "Schema version must stay 1 after rolled-back migration.")
		var leaked_tbl := store.query_rows("SELECT name FROM sqlite_master WHERE type='table' AND name='temp_should_rollback';")
		_assert(leaked_tbl.size() == 0, "Rolled-back migration table must not exist.")

		# 4. Checksum tamper detection check.
		var tampered_migrations := GatewayMigrations.get_builtin_migrations()
		var v1_copy: Dictionary = tampered_migrations[0].duplicate(true)
		v1_copy["name"] = "001_tampered_name"
		tampered_migrations[0] = v1_copy
		var tamper_res := migrator.apply_pending(store, tampered_migrations)
		_assert(not tamper_res.get("ok", true), "Expected checksum mismatch error on altered applied migration.")

		# 5. Topology helper assertions.
		_assert(WorldTopology.is_valid_shard_id("shard_01"), "shard_01 should be valid.")
		_assert(WorldTopology.is_valid_shard_id("shard_02"), "shard_02 should be valid.")
		_assert(not WorldTopology.is_valid_shard_id("oakland_only"), "oakland_only must not be a shard.")
		_assert(WorldTopology.is_valid_city_id("oakland"), "oakland should be valid city.")
		_assert(WorldTopology.is_valid_city_id("chicago"), "chicago should be valid city.")

		_assert(store.close(), "Failed clean close: %s" % store.get_last_error())

	_cleanup_test_dir(test_dir)

	if _failures.is_empty():
		print("STAGE 2.2 SCHEMA MIGRATIONS TEST PASSED.")
		quit(0)
	else:
		printerr("STAGE 2.2 SCHEMA MIGRATIONS TEST FAILED (%d failures)." % _failures.size())
		quit(1)
