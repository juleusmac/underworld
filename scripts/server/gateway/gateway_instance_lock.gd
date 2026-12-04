class_name GatewayInstanceLock
extends RefCounted
## Exclusive instance lock preventing two Gateway processes from claiming the same SQLite directory.
## Combines an in-process registry with a kernel-enforced SQLite EXCLUSIVE lock (gateway.lock.db).

const LOCK_FILENAME := "gateway.lock"
const LOCK_DB_FILENAME := "gateway.lock.db"

static var _in_process_locks: Dictionary = {}

var _db_dir_key: String = ""
var _lock_path: String = ""
var _lock_db_path: String = ""
var _lock_db: SQLite = null
var _is_locked: bool = false
var _last_error: String = ""


func get_last_error() -> String:
	return _last_error


func is_locked() -> bool:
	return _is_locked


func get_lock_path() -> String:
	return _lock_path


func acquire(db_dir: String, listen_host: String = "", listen_port: int = 0) -> Dictionary:
	_last_error = ""
	if _is_locked:
		return {"ok": true, "already_locked": true, "lock_path": _lock_path}

	var dir_check := SQLiteGatewayStore.is_path_allowed_for_db(db_dir.path_join(LOCK_FILENAME))
	if not dir_check.get("ok", false):
		_last_error = String(dir_check.get("error", "Invalid lock directory."))
		return {"ok": false, "code": "ERR_INVALID_LOCK_DIR", "error": _last_error}

	var resolved_lock := String(dir_check["resolved_path"])
	var parent_dir := resolved_lock.get_base_dir()
	var dir_key := parent_dir.to_lower()

	if _in_process_locks.has(dir_key):
		_last_error = "Gateway database directory '%s' is already claimed by this process." % parent_dir
		return {"ok": false, "code": "ERR_GATEWAY_LOCKED", "error": _last_error, "owner_pid": OS.get_process_id()}

	var mk_err := DirAccess.make_dir_recursive_absolute(parent_dir)
	if mk_err != OK:
		_last_error = "Failed creating lock directory '%s' (err=%d)." % [parent_dir, mk_err]
		return {"ok": false, "code": "ERR_LOCK_IO", "error": _last_error}

	if not ClassDB.class_exists(&"SQLite"):
		_last_error = "SQLite GDExtension is required for Gateway instance locking."
		return {"ok": false, "code": "ERR_SQLITE_MISSING", "error": _last_error}

	var had_stale_marker := FileAccess.file_exists(resolved_lock)
	var lock_db_path := parent_dir.path_join(LOCK_DB_FILENAME)

	var lock_db := SQLite.new()
	lock_db.path = lock_db_path
	lock_db.default_extension = ""
	lock_db.verbosity_level = SQLite.VerbosityLevel.QUIET
	if not lock_db.open_db():
		_last_error = "Failed opening Gateway lock sentinel '%s': %s" % [lock_db_path, lock_db.error_message]
		return {"ok": false, "code": "ERR_GATEWAY_LOCKED", "error": _last_error}

	# Configure immediate failure on lock conflict and acquire kernel-level EXCLUSIVE transaction lock.
	var lock_ok := (
		lock_db.query("PRAGMA busy_timeout = 0;")
		and lock_db.query("PRAGMA locking_mode = EXCLUSIVE;")
		and lock_db.query("BEGIN EXCLUSIVE;")
		and lock_db.query(
			"""CREATE TABLE IF NOT EXISTS gateway_lock (
				id INTEGER PRIMARY KEY CHECK (id = 1),
				pid INTEGER NOT NULL,
				acquired_at INTEGER NOT NULL,
				listen_host TEXT NOT NULL,
				listen_port INTEGER NOT NULL
			);"""
		)
	)

	var acquired_at := int(Time.get_unix_time_from_system())
	if lock_ok:
		lock_ok = lock_db.query_with_bindings(
			"INSERT OR REPLACE INTO gateway_lock (id, pid, acquired_at, listen_host, listen_port) VALUES (1, ?, ?, ?, ?);",
			[OS.get_process_id(), acquired_at, listen_host, listen_port]
		)

	if not lock_ok:
		var err_msg := lock_db.error_message
		if lock_db.get_autocommit() == 0:
			lock_db.query("ROLLBACK;")
		lock_db.close_db()
		_last_error = "Gateway database directory '%s' is locked by another live Gateway process (%s)." % [parent_dir, err_msg]
		return {"ok": false, "code": "ERR_GATEWAY_LOCKED", "error": _last_error}

	# Write human-readable lock marker (protected by the held EXCLUSIVE DB lock above).
	var marker := FileAccess.open(resolved_lock, FileAccess.WRITE)
	if marker != null:
		marker.store_string(JSON.stringify({
			"pid": OS.get_process_id(),
			"acquired_at": acquired_at,
			"listen_host": listen_host,
			"listen_port": listen_port
		}))
		marker.close()

	_in_process_locks[dir_key] = true
	_db_dir_key = dir_key
	_lock_path = resolved_lock
	_lock_db_path = lock_db_path
	_lock_db = lock_db
	_is_locked = true

	return {
		"ok": true,
		"lock_path": _lock_path,
		"pid": OS.get_process_id(),
		"recovered_stale": had_stale_marker
	}


func release() -> bool:
	var ok := true
	if _lock_db != null:
		if _lock_db.get_autocommit() == 0:
			_lock_db.query("COMMIT;")
		_lock_db.query("PRAGMA locking_mode = NORMAL;")
		if not _lock_db.close_db():
			ok = false
		_lock_db = null

	if not _lock_path.is_empty() and FileAccess.file_exists(_lock_path):
		if DirAccess.remove_absolute(_lock_path) != OK:
			ok = false
	if not _lock_db_path.is_empty() and FileAccess.file_exists(_lock_db_path):
		if DirAccess.remove_absolute(_lock_db_path) != OK:
			ok = false

	if not _db_dir_key.is_empty():
		_in_process_locks.erase(_db_dir_key)

	_db_dir_key = ""
	_lock_path = ""
	_lock_db_path = ""
	_is_locked = false
	return ok
