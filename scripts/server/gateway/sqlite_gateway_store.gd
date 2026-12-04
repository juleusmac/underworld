class_name SQLiteGatewayStore
extends RefCounted
## Exclusive Gateway-owned SQLite connection wrapper.
## Enforces non-OneDrive/non-project storage, WAL mode, foreign keys, and explicit transactions.

const SYNC_FULL := "FULL"
const SYNC_NORMAL := "NORMAL"

var _db: SQLite = null
var _db_path: String = ""
var _last_error: String = ""
var _is_open: bool = false


static func default_gateway_data_dir() -> String:
	return OS.get_user_data_dir().path_join("gateway_data")


static func is_path_allowed_for_db(raw_path: String) -> Dictionary:
	var trimmed := raw_path.strip_edges()
	if trimmed.is_empty():
		return {"ok": false, "error": "Database path cannot be empty."}
	if trimmed.begins_with("res://"):
		return {"ok": false, "error": "Database path cannot reside inside res:// (%s)." % trimmed}
	if trimmed.find(":memory:") != -1:
		return {"ok": true, "resolved_path": trimmed}

	var resolved := ProjectSettings.globalize_path(trimmed).replace("\\", "/")
	var project_root := ProjectSettings.globalize_path("res://").replace("\\", "/")
	if not project_root.ends_with("/"):
		project_root += "/"

	if resolved.to_lower().begins_with(project_root.to_lower()):
		return {"ok": false, "error": "Database path cannot reside inside project directory: %s" % resolved}

	if resolved.findn("/onedrive/") != -1:
		return {"ok": false, "error": "Database path cannot reside inside an OneDrive-synced folder: %s" % resolved}

	return {"ok": true, "resolved_path": resolved}


func open(db_path: String, synchronous_mode: String = SYNC_FULL, busy_timeout_ms: int = 5000) -> bool:
	_last_error = ""
	if _is_open:
		_last_error = "Database connection is already open."
		return false

	if synchronous_mode != SYNC_FULL and synchronous_mode != SYNC_NORMAL:
		_last_error = "Unsupported synchronous mode: %s" % synchronous_mode
		return false

	var path_check := is_path_allowed_for_db(db_path)
	if not path_check.get("ok", false):
		_last_error = String(path_check.get("error", "Invalid database path."))
		return false

	var resolved_path := String(path_check["resolved_path"])
	if resolved_path.find(":memory:") == -1:
		var parent_dir := resolved_path.get_base_dir()
		if not parent_dir.is_empty():
			var mk_err := DirAccess.make_dir_recursive_absolute(parent_dir)
			if mk_err != OK:
				_last_error = "Failed to create database directory '%s' (err=%d)." % [parent_dir, mk_err]
				return false

	if not ClassDB.class_exists(&"SQLite"):
		_last_error = "SQLite GDExtension class is not registered in ClassDB."
		return false

	var db := SQLite.new()
	db.path = resolved_path
	db.default_extension = ""
	db.foreign_keys = true
	db.verbosity_level = SQLite.VerbosityLevel.QUIET

	if not db.open_db():
		_last_error = "Failed to open SQLite database at '%s': %s" % [resolved_path, db.error_message]
		return false

	_db = db
	_db_path = resolved_path
	_is_open = true

	var pragmas := [
		"PRAGMA busy_timeout = %d;" % maxi(0, busy_timeout_ms),
		"PRAGMA journal_mode = WAL;",
		"PRAGMA synchronous = %s;" % synchronous_mode,
		"PRAGMA foreign_keys = ON;"
	]
	for pragma_sql in pragmas:
		if not execute(pragma_sql):
			var err_copy := _last_error
			close()
			_last_error = err_copy
			return false

	return true


func close() -> bool:
	_last_error = ""
	if not _is_open or _db == null:
		_is_open = false
		_db = null
		_db_path = ""
		return true

	if _db.get_autocommit() == 0:
		_db.query("ROLLBACK;")

	var closed := _db.close_db()
	if not closed:
		_last_error = "Failed to close SQLite database: %s" % _db.error_message
	_db = null
	_db_path = ""
	_is_open = false
	return closed


func is_open() -> bool:
	return _is_open and _db != null


func get_db_path() -> String:
	return _db_path


func get_last_error() -> String:
	return _last_error


func is_in_transaction() -> bool:
	if not is_open():
		return false
	return _db.get_autocommit() == 0


func execute(sql: String, bindings: Array = []) -> bool:
	_last_error = ""
	if not is_open():
		_last_error = "Database is not open."
		return false

	var ok := false
	if bindings.is_empty():
		ok = _db.query(sql)
	else:
		ok = _db.query_with_bindings(sql, bindings)

	if not ok:
		_last_error = _db.error_message if not _db.error_message.is_empty() else "SQLite query failed."
	return ok


func query_rows(sql: String, bindings: Array = []) -> Array:
	if not execute(sql, bindings):
		return []
	return _db.query_result.duplicate(true)


func get_last_rows() -> Array:
	if not is_open():
		return []
	return _db.query_result.duplicate(true)


func backup_to(destination_path: String) -> bool:
	_last_error = ""
	if not is_open():
		_last_error = "Cannot back up while database is closed."
		return false
	var path_check := is_path_allowed_for_db(destination_path)
	if not path_check.get("ok", false):
		_last_error = String(path_check.get("error", "Invalid backup path."))
		return false
	var resolved := String(path_check["resolved_path"])
	var parent_dir := resolved.get_base_dir()
	if not parent_dir.is_empty():
		var mk_err := DirAccess.make_dir_recursive_absolute(parent_dir)
		if mk_err != OK:
			_last_error = "Failed creating backup directory '%s' (err=%d)." % [parent_dir, mk_err]
			return false
	if not _db.backup_to(resolved):
		_last_error = _db.error_message if not _db.error_message.is_empty() else "SQLite backup_to failed."
		return false
	return true


func restore_from(source_path: String) -> bool:
	_last_error = ""
	if not is_open():
		_last_error = "Cannot restore into a closed database handle."
		return false
	var path_check := is_path_allowed_for_db(source_path)
	if not path_check.get("ok", false):
		_last_error = String(path_check.get("error", "Invalid restore source path."))
		return false
	var resolved := String(path_check["resolved_path"])
	if not FileAccess.file_exists(resolved):
		_last_error = "Backup source file does not exist: %s" % resolved
		return false
	if not _db.restore_from(resolved):
		_last_error = _db.error_message if not _db.error_message.is_empty() else "SQLite restore_from failed."
		return false
	return true


func integrity_check() -> Dictionary:
	if not is_open():
		return {"ok": false, "error": "Database is not open."}
	var rows := query_rows("PRAGMA integrity_check;")
	if not _last_error.is_empty():
		return {"ok": false, "error": _last_error}
	if rows.size() != 1:
		return {"ok": false, "error": "PRAGMA integrity_check returned %d rows." % rows.size(), "rows": rows}
	var val := String(rows[0].values()[0]) if not rows[0].is_empty() else ""
	if val.to_lower() != "ok":
		return {"ok": false, "error": "Integrity check failed: %s" % val}
	return {"ok": true}


func wal_checkpoint_truncate() -> bool:
	return execute("PRAGMA wal_checkpoint(TRUNCATE);")


func begin_immediate() -> bool:
	if is_in_transaction():
		_last_error = "Transaction already active."
		return false
	return execute("BEGIN IMMEDIATE;")


func commit() -> bool:
	if not is_in_transaction():
		_last_error = "No active transaction to commit."
		return false
	return execute("COMMIT;")


func rollback() -> bool:
	if not is_in_transaction():
		_last_error = "No active transaction to roll back."
		return false
	return execute("ROLLBACK;")


func set_synchronous_mode(synchronous_mode: String) -> bool:
	if synchronous_mode != SYNC_FULL and synchronous_mode != SYNC_NORMAL:
		_last_error = "Unsupported synchronous mode: %s" % synchronous_mode
		return false
	return execute("PRAGMA synchronous = %s;" % synchronous_mode)


func get_pragma_scalar(pragma_name: String) -> Variant:
	var rows := query_rows("PRAGMA %s;" % pragma_name)
	if rows.is_empty():
		return null
	var first_row: Dictionary = rows[0]
	if first_row.is_empty():
		return null
	return first_row.values()[0]


func get_sqlite_version() -> String:
	var rows := query_rows("SELECT sqlite_version() AS version;")
	if rows.is_empty():
		return ""
	return String(rows[0].get("version", ""))
