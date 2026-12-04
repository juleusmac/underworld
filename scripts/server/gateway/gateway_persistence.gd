class_name GatewayPersistence
extends RefCounted
## Centralized single-writer SQLite persistence engine for the Gateway.
## Owns the single DB connection, serialized write queue, migrations, backups, and recovery.

const DB_FILENAME := "gateway.db"
const BACKUPS_DIRNAME := "backups"
const DEFAULT_MAX_BACKUPS := 10

var _store: SQLiteGatewayStore = null
var _migrations: GatewayMigrations = GatewayMigrations.new()
var _db_dir: String = ""
var _db_path: String = ""
var _backups_dir: String = ""
var _synchronous_mode: String = SQLiteGatewayStore.SYNC_FULL
var _busy_timeout_ms: int = 5000

var _is_writing: bool = false
var _write_queue: Array[Dictionary] = []
var _backup_seq: int = 0
var _last_error: String = ""


func get_last_error() -> String:
	return _last_error


func is_ready() -> bool:
	return _store != null and _store.is_open()


func get_db_path() -> String:
	return _db_path


func get_backups_dir() -> String:
	return _backups_dir


func get_store_version() -> String:
	return _store.get_sqlite_version() if is_ready() else ""


func get_schema_version() -> int:
	return _migrations.get_current_version(_store) if is_ready() else -1


func startup(
	db_dir: String = "",
	synchronous_mode: String = SQLiteGatewayStore.SYNC_FULL,
	auto_recover_corrupt: bool = false,
	busy_timeout_ms: int = 5000
) -> Dictionary:
	_last_error = ""
	if is_ready():
		return {"ok": true, "already_running": true, "schema_version": get_schema_version()}

	var target_dir := db_dir.strip_edges()
	if target_dir.is_empty():
		target_dir = SQLiteGatewayStore.default_gateway_data_dir()

	var resolved_dir_check := SQLiteGatewayStore.is_path_allowed_for_db(target_dir.path_join(DB_FILENAME))
	if not resolved_dir_check.get("ok", false):
		_last_error = String(resolved_dir_check.get("error", "Invalid gateway db directory."))
		return {"ok": false, "error": _last_error}

	_db_path = String(resolved_dir_check["resolved_path"])
	_db_dir = _db_path.get_base_dir()
	_backups_dir = _db_dir.path_join(BACKUPS_DIRNAME)
	_synchronous_mode = synchronous_mode
	_busy_timeout_ms = busy_timeout_ms

	var mk_db_err := DirAccess.make_dir_recursive_absolute(_db_dir)
	if mk_db_err != OK:
		_last_error = "Failed creating db dir '%s' (err=%d)." % [_db_dir, mk_db_err]
		return {"ok": false, "error": _last_error}

	var mk_bak_err := DirAccess.make_dir_recursive_absolute(_backups_dir)
	if mk_bak_err != OK:
		_last_error = "Failed creating backups dir '%s' (err=%d)." % [_backups_dir, mk_bak_err]
		return {"ok": false, "error": _last_error}

	var pre_existing := FileAccess.file_exists(_db_path)
	var recovered := false

	var open_res := _open_and_check_integrity()
	if not open_res.get("ok", false):
		if not auto_recover_corrupt:
			_last_error = String(open_res.get("error", "Database integrity verification failed."))
			return {"ok": false, "error": _last_error, "corrupted": true}

		var rec_res := restore_from_latest_valid_backup()
		if not rec_res.get("ok", false):
			_last_error = "Auto-recovery failed: %s" % String(rec_res.get("error", "unknown"))
			return {"ok": false, "error": _last_error, "corrupted": true}
		recovered = true
		pre_existing = true

	var current_ver := _migrations.get_current_version(_store)
	if current_ver < 0:
		_last_error = _migrations.get_last_error()
		_store.close()
		_store = null
		return {"ok": false, "error": _last_error}

	var pending_res := _migrations.get_pending_migrations(_store)
	if not pending_res.get("ok", false):
		_last_error = String(pending_res.get("error", "Failed reading pending migrations."))
		_store.close()
		_store = null
		return {"ok": false, "error": _last_error}

	var pending: Array = pending_res["pending"]
	if pre_existing and current_ver > 0 and not pending.is_empty():
		var pre_bak := create_backup("pre_migration_v%d" % current_ver)
		if not pre_bak.get("ok", false):
			_last_error = "Pre-migration backup failed: %s" % String(pre_bak.get("error", ""))
			_store.close()
			_store = null
			return {"ok": false, "error": _last_error}

	var mig_res := _migrations.apply_pending(_store)
	if not mig_res.get("ok", false):
		_last_error = String(mig_res.get("error", "Migration failed."))
		_store.close()
		_store = null
		return {"ok": false, "error": _last_error}

	var stale_res := recover_stale_sessions()
	if not stale_res.get("ok", false):
		_last_error = String(stale_res.get("error", "Failed recovering stale sessions."))
		_store.close()
		_store = null
		return {"ok": false, "error": _last_error}

	return {
		"ok": true,
		"db_path": _db_path,
		"backups_dir": _backups_dir,
		"recovered_from_backup": recovered,
		"schema_version": get_schema_version(),
		"migrations_applied": mig_res.get("applied_count", 0),
		"cleared_stale_leases": stale_res.get("cleared_leases", 0)
	}


func _open_and_check_integrity() -> Dictionary:
	var store := SQLiteGatewayStore.new()
	if not store.open(_db_path, _synchronous_mode, _busy_timeout_ms):
		return {"ok": false, "error": "Failed opening database: %s" % store.get_last_error()}

	var check := store.integrity_check()
	if not check.get("ok", false):
		var err := String(check.get("error", "Integrity check failed."))
		store.close()
		return {"ok": false, "error": err}

	_store = store
	return {"ok": true}


func shutdown(create_shutdown_backup: bool = true, max_backups: int = DEFAULT_MAX_BACKUPS) -> Dictionary:
	_last_error = ""
	if not is_ready():
		return {"ok": true, "already_closed": true}

	drain_queue()

	var backup_path := ""
	if create_shutdown_backup:
		var bak := create_backup("shutdown", max_backups)
		if not bak.get("ok", false):
			var bak_err := String(bak.get("error", "Shutdown backup failed."))
			_store.close()
			_store = null
			_last_error = bak_err
			return {"ok": false, "error": bak_err}
		backup_path = String(bak.get("backup_path", ""))

	_store.wal_checkpoint_truncate()
	var closed := _store.close()
	var err := _store.get_last_error()
	_store = null
	if not closed:
		_last_error = err
		return {"ok": false, "error": err}

	return {"ok": true, "shutdown_backup_path": backup_path}


func query_rows(sql: String, bindings: Array = []) -> Dictionary:
	_last_error = ""
	if not is_ready():
		_last_error = "Gateway persistence is not ready."
		return {"ok": false, "error": _last_error, "rows": []}
	if not _store.execute(sql, bindings):
		_last_error = _store.get_last_error()
		return {"ok": false, "error": _last_error, "rows": []}
	return {"ok": true, "rows": _store.get_last_rows()}


func enqueue_write(op_name: String, fn: Callable, callback: Callable = Callable(), request_id: String = "") -> void:
	_write_queue.append({
		"op_name": op_name,
		"fn": fn,
		"callback": callback,
		"request_id": request_id.strip_edges()
	})


func get_pending_write_count() -> int:
	return _write_queue.size()


func drain_queue() -> int:
	var processed := 0
	if _is_writing:
		return 0
	while not _write_queue.is_empty():
		var item: Dictionary = _write_queue.pop_front()
		var res := _execute_single_write_tx(
			String(item["op_name"]),
			item["fn"] as Callable,
			String(item["request_id"])
		)
		var cb: Callable = item["callback"]
		if cb.is_valid():
			cb.call(res)
		processed += 1
	return processed


func execute_write(op_name: String, fn: Callable, request_id: String = "") -> Dictionary:
	if not is_ready():
		_last_error = "Gateway persistence is not ready."
		return {"ok": false, "error": _last_error}
	if _is_writing:
		_last_error = "Rejected nested write '%s' inside an active serialized transaction." % op_name
		return {"ok": false, "error": _last_error}
	drain_queue()
	return _execute_single_write_tx(op_name, fn, request_id.strip_edges())


func _execute_single_write_tx(op_name: String, fn: Callable, request_id: String) -> Dictionary:
	_last_error = ""
	if not is_ready():
		_last_error = "Gateway persistence is not ready."
		return {"ok": false, "error": _last_error}
	if _is_writing:
		_last_error = "Serialized write re-entrancy violation."
		return {"ok": false, "error": _last_error}
	if not fn.is_valid():
		_last_error = "Invalid write callable for '%s'." % op_name
		return {"ok": false, "error": _last_error}

	_is_writing = true
	var result := _run_tx_body(op_name, fn, request_id)
	_is_writing = false
	if not result.get("ok", false):
		_last_error = String(result.get("error", "Write transaction failed."))
	return result


func _run_tx_body(op_name: String, fn: Callable, request_id: String) -> Dictionary:
	if not _store.begin_immediate():
		return {"ok": false, "error": "Failed starting BEGIN IMMEDIATE for '%s': %s" % [op_name, _store.get_last_error()]}

	if not request_id.is_empty():
		var cached := _store.query_rows(
			"SELECT result_json FROM processed_requests WHERE request_id = ?;",
			[request_id]
		)
		if not _store.get_last_error().is_empty():
			_store.rollback()
			return {"ok": false, "error": _store.get_last_error()}
		if not cached.is_empty():
			_store.rollback()
			var parsed: Variant = JSON.parse_string(String(cached[0]["result_json"]))
			var replay: Dictionary = parsed as Dictionary if typeof(parsed) == TYPE_DICTIONARY else {}
			var out: Dictionary = replay.duplicate(true)
			out["ok"] = true
			out["idempotent_replay"] = true
			return out

	var cb_result_var: Variant = fn.call(_store)
	if typeof(cb_result_var) != TYPE_DICTIONARY:
		_store.rollback()
		return {"ok": false, "error": "Write callback '%s' must return a Dictionary." % op_name}

	var cb_result: Dictionary = (cb_result_var as Dictionary).duplicate(true)
	if not cb_result.get("ok", false):
		_store.rollback()
		if _store.is_in_transaction():
			return {"ok": false, "error": "Transaction still open after rollback."}
		return cb_result

	if not request_id.is_empty():
		var payload_json := JSON.stringify(cb_result)
		var rec_ok := _store.execute(
			"INSERT INTO processed_requests (request_id, operation, result_json, created_at) VALUES (?, ?, ?, ?);",
			[request_id, op_name, payload_json, Time.get_unix_time_from_system()]
		)
		if not rec_ok:
			var err := _store.get_last_error()
			_store.rollback()
			return {"ok": false, "error": "Failed recording idempotency key '%s': %s" % [request_id, err]}

	if not _store.commit():
		var commit_err := _store.get_last_error()
		_store.rollback()
		return {"ok": false, "error": "Commit failed for '%s': %s" % [op_name, commit_err]}

	if _store.is_in_transaction():
		_store.rollback()
		return {"ok": false, "error": "Autocommit was not restored after COMMIT."}

	return cb_result


func create_backup(label: String = "manual", max_backups: int = DEFAULT_MAX_BACKUPS) -> Dictionary:
	_last_error = ""
	if not is_ready():
		_last_error = "Cannot back up when database is not open."
		return {"ok": false, "error": _last_error}
	if _is_writing or _store.is_in_transaction():
		_last_error = "Cannot take backup inside an active transaction."
		return {"ok": false, "error": _last_error}

	var mk_err := DirAccess.make_dir_recursive_absolute(_backups_dir)
	if mk_err != OK:
		_last_error = "Failed ensuring backup dir '%s' (err=%d)." % [_backups_dir, mk_err]
		return {"ok": false, "error": _last_error}

	_backup_seq += 1
	var clean_label := label.strip_edges().replace(" ", "_")
	if clean_label.is_empty():
		clean_label = "backup"
	var stamp := "%d_%04d" % [Time.get_unix_time_from_system(), _backup_seq]
	var final_name := "gateway_%s_%s.db" % [stamp, clean_label]
	var final_path := _backups_dir.path_join(final_name)
	var tmp_path := final_path + ".tmp"

	if FileAccess.file_exists(tmp_path):
		DirAccess.remove_absolute(tmp_path)

	if not _store.backup_to(tmp_path):
		var err := _store.get_last_error()
		if FileAccess.file_exists(tmp_path):
			DirAccess.remove_absolute(tmp_path)
		_last_error = "SQLite backup_to failed: %s" % err
		return {"ok": false, "error": _last_error}

	var verify := verify_backup_file(tmp_path)
	if not verify.get("ok", false):
		if FileAccess.file_exists(tmp_path):
			DirAccess.remove_absolute(tmp_path)
		_last_error = "Staged backup failed integrity check: %s" % String(verify.get("error", ""))
		return {"ok": false, "error": _last_error}

	var ren_err := DirAccess.rename_absolute(tmp_path, final_path)
	if ren_err != OK:
		if FileAccess.file_exists(tmp_path):
			DirAccess.remove_absolute(tmp_path)
		_last_error = "Failed promoting staged backup to '%s' (err=%d)." % [final_path, ren_err]
		return {"ok": false, "error": _last_error}

	_prune_backups(max_backups)
	return {"ok": true, "backup_path": final_path, "file_name": final_name}


static func verify_backup_file(backup_path: String) -> Dictionary:
	var resolved := ProjectSettings.globalize_path(backup_path.strip_edges()).replace("\\", "/")
	if not FileAccess.file_exists(resolved):
		return {"ok": false, "error": "Backup file does not exist: %s" % resolved}

	var checker := SQLiteGatewayStore.new()
	if not checker.open(resolved, SQLiteGatewayStore.SYNC_NORMAL, 2000):
		return {"ok": false, "error": "Failed opening backup '%s': %s" % [resolved, checker.get_last_error()]}

	var check := checker.integrity_check()
	checker.close()
	return check


func list_backups() -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	if _backups_dir.is_empty() or not DirAccess.dir_exists_absolute(_backups_dir):
		return entries

	var dir := DirAccess.open(_backups_dir)
	if dir == null:
		return entries

	dir.list_dir_begin()
	var fname := dir.get_next()
	while fname != "":
		if not dir.current_is_dir() and fname.begins_with("gateway_") and fname.ends_with(".db"):
			var full := _backups_dir.path_join(fname)
			entries.append({
				"file_name": fname,
				"path": full,
				"modified_time": FileAccess.get_modified_time(full)
			})
		fname = dir.get_next()
	dir.list_dir_end()

	entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ma := int(a["modified_time"])
		var mb := int(b["modified_time"])
		if ma != mb:
			return ma > mb
		return String(a["file_name"]) > String(b["file_name"])
	)
	return entries


func _prune_backups(max_backups: int) -> void:
	if max_backups <= 0:
		return
	var backups := list_backups()
	for i in range(max_backups, backups.size()):
		DirAccess.remove_absolute(String(backups[i]["path"]))


func restore_from_backup(backup_path: String) -> Dictionary:
	_last_error = ""
	if _db_path.is_empty():
		_last_error = "Gateway database path is not configured."
		return {"ok": false, "error": _last_error}

	var resolved_bak := ProjectSettings.globalize_path(backup_path.strip_edges()).replace("\\", "/")
	var check := verify_backup_file(resolved_bak)
	if not check.get("ok", false):
		_last_error = "Backup verification failed before restore: %s" % String(check.get("error", ""))
		return {"ok": false, "error": _last_error}

	if _store != null and _store.is_open():
		_store.close()
	_store = null

	if FileAccess.file_exists(_db_path):
		var corrupt_copy := _backups_dir.path_join("pre_restore_%d.db" % Time.get_unix_time_from_system())
		DirAccess.rename_absolute(_db_path, corrupt_copy)

	for suffix: String in ["-wal", "-shm"]:
		var sidecar: String = _db_path + suffix
		if FileAccess.file_exists(sidecar):
			DirAccess.remove_absolute(sidecar)

	var target := SQLiteGatewayStore.new()
	if not target.open(_db_path, _synchronous_mode, _busy_timeout_ms):
		_last_error = "Failed creating fresh target DB during restore: %s" % target.get_last_error()
		return {"ok": false, "error": _last_error}

	if not target.restore_from(resolved_bak):
		var err := target.get_last_error()
		target.close()
		_last_error = "Failed restoring from backup '%s': %s" % [resolved_bak, err]
		return {"ok": false, "error": _last_error}

	var post_check := target.integrity_check()
	if not post_check.get("ok", false):
		var err := String(post_check.get("error", "Post-restore integrity check failed."))
		target.close()
		_last_error = err
		return {"ok": false, "error": _last_error}

	_store = target

	var mig_res := _migrations.apply_pending(_store)
	if not mig_res.get("ok", false):
		_last_error = String(mig_res.get("error", "Migration failed after restore."))
		return {"ok": false, "error": _last_error}

	var stale_res := recover_stale_sessions()
	if not stale_res.get("ok", false):
		_last_error = String(stale_res.get("error", "Lease cleanup failed after restore."))
		return {"ok": false, "error": _last_error}

	return {
		"ok": true,
		"restored_from": resolved_bak,
		"schema_version": get_schema_version(),
		"cleared_stale_leases": stale_res.get("cleared_leases", 0)
	}


func restore_from_latest_valid_backup() -> Dictionary:
	var backups := list_backups()
	if backups.is_empty():
		return {"ok": false, "error": "No backups available in '%s'." % _backups_dir}

	for entry in backups:
		var path := String(entry["path"])
		var verify := verify_backup_file(path)
		if verify.get("ok", false):
			return restore_from_backup(path)

	return {"ok": false, "error": "No valid integrity-checked backup found."}


func recover_stale_sessions(now_ts: int = -1, clear_all_leases_on_boot: bool = false) -> Dictionary:
	var effective_now: int = now_ts if now_ts >= 0 else int(Time.get_unix_time_from_system())
	return execute_write("recover_stale_sessions", func(store: SQLiteGatewayStore) -> Dictionary:
		var count_rows := []
		if clear_all_leases_on_boot:
			count_rows = store.query_rows("SELECT COUNT(*) AS cnt FROM session_leases;")
			if not store.execute("DELETE FROM session_leases;"):
				return {"ok": false, "error": store.get_last_error()}
		else:
			count_rows = store.query_rows("SELECT COUNT(*) AS cnt FROM session_leases WHERE expires_at <= ?;", [effective_now])
			if not store.execute("DELETE FROM session_leases WHERE expires_at <= ?;", [effective_now]):
				return {"ok": false, "error": store.get_last_error()}

		if not store.execute("DELETE FROM account_sessions WHERE expires_at <= ? OR revoked = 1;", [effective_now]):
			return {"ok": false, "error": store.get_last_error()}

		var cleared := int(count_rows[0]["cnt"]) if not count_rows.is_empty() else 0
		return {"ok": true, "cleared_leases": cleared}
	)
