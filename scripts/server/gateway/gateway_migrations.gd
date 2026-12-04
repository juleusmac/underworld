class_name GatewayMigrations
extends RefCounted
## Numbered forward-only schema migrations for the centralized Gateway SQLite database.

var _last_error: String = ""


func get_last_error() -> String:
	return _last_error


static func get_builtin_migrations() -> Array[Dictionary]:
	return [
		{
			"version": 1,
			"name": "001_initial_gateway_schema",
			"statements": [
				"""CREATE TABLE IF NOT EXISTS accounts (
					id INTEGER PRIMARY KEY AUTOINCREMENT,
					username TEXT NOT NULL,
					username_norm TEXT NOT NULL UNIQUE,
					password_salt TEXT NOT NULL,
					password_hash TEXT NOT NULL,
					hash_iterations INTEGER NOT NULL,
					status TEXT NOT NULL DEFAULT 'active' CHECK (status IN ('active', 'suspended', 'banned')),
					created_at INTEGER NOT NULL,
					updated_at INTEGER NOT NULL
				);""",
				"""CREATE TABLE IF NOT EXISTS account_sessions (
					token_hash TEXT PRIMARY KEY,
					account_id INTEGER NOT NULL REFERENCES accounts(id) ON DELETE CASCADE,
					created_at INTEGER NOT NULL,
					expires_at INTEGER NOT NULL,
					revoked INTEGER NOT NULL DEFAULT 0 CHECK (revoked IN (0, 1))
				);""",
				"""CREATE INDEX IF NOT EXISTS idx_account_sessions_account
					ON account_sessions(account_id);""",
				"""CREATE TABLE IF NOT EXISTS characters (
					id INTEGER PRIMARY KEY AUTOINCREMENT,
					account_id INTEGER NOT NULL REFERENCES accounts(id) ON DELETE CASCADE,
					name TEXT NOT NULL,
					name_norm TEXT NOT NULL UNIQUE,
					shard_id TEXT NOT NULL,
					current_city_id TEXT NOT NULL CHECK (current_city_id IN ('oakland', 'chicago')),
					cash_cents INTEGER NOT NULL DEFAULT 0 CHECK (cash_cents >= 0),
					bank_cents INTEGER NOT NULL DEFAULT 0 CHECK (bank_cents >= 0),
					career_id TEXT NOT NULL DEFAULT '',
					career_rank_key TEXT NOT NULL DEFAULT '',
					influence_state_json TEXT NOT NULL DEFAULT '{}',
					appearance_json TEXT NOT NULL DEFAULT '{}',
					created_at INTEGER NOT NULL,
					updated_at INTEGER NOT NULL
				);""",
				"""CREATE INDEX IF NOT EXISTS idx_characters_account
					ON characters(account_id);""",
				"""CREATE INDEX IF NOT EXISTS idx_characters_shard
					ON characters(shard_id, current_city_id);""",
				"""CREATE TABLE IF NOT EXISTS character_city_states (
					character_id INTEGER NOT NULL REFERENCES characters(id) ON DELETE CASCADE,
					city_id TEXT NOT NULL CHECK (city_id IN ('oakland', 'chicago')),
					heat_level INTEGER NOT NULL DEFAULT 0 CHECK (heat_level >= 0),
					reputation_score INTEGER NOT NULL DEFAULT 0,
					pos_x REAL NOT NULL DEFAULT 0.0,
					pos_y REAL NOT NULL DEFAULT 0.0,
					pos_z REAL NOT NULL DEFAULT 0.0,
					city_data_json TEXT NOT NULL DEFAULT '{}',
					updated_at INTEGER NOT NULL,
					PRIMARY KEY (character_id, city_id)
				);""",
				"""CREATE TABLE IF NOT EXISTS session_leases (
					character_id INTEGER PRIMARY KEY REFERENCES characters(id) ON DELETE CASCADE,
					account_id INTEGER NOT NULL UNIQUE REFERENCES accounts(id) ON DELETE CASCADE,
					lease_id TEXT NOT NULL UNIQUE,
					shard_id TEXT NOT NULL,
					city_id TEXT NOT NULL CHECK (city_id IN ('oakland', 'chicago')),
					join_ticket_hash TEXT NOT NULL DEFAULT '',
					state TEXT NOT NULL CHECK (state IN ('pending_claim', 'active', 'transferring')),
					acquired_at INTEGER NOT NULL,
					heartbeat_at INTEGER NOT NULL,
					expires_at INTEGER NOT NULL
				);""",
				"""CREATE INDEX IF NOT EXISTS idx_session_leases_shard
					ON session_leases(shard_id, city_id);""",
				"""CREATE TABLE IF NOT EXISTS economy_ledger (
					id INTEGER PRIMARY KEY AUTOINCREMENT,
					character_id INTEGER NOT NULL REFERENCES characters(id) ON DELETE CASCADE,
					shard_id TEXT NOT NULL,
					city_id TEXT NOT NULL CHECK (city_id IN ('oakland', 'chicago')),
					delta_cash_cents INTEGER NOT NULL,
					delta_bank_cents INTEGER NOT NULL,
					reason TEXT NOT NULL,
					request_id TEXT NOT NULL UNIQUE,
					created_at INTEGER NOT NULL
				);""",
				"""CREATE INDEX IF NOT EXISTS idx_economy_ledger_character
					ON economy_ledger(character_id, created_at);""",
				"""CREATE TABLE IF NOT EXISTS processed_requests (
					request_id TEXT PRIMARY KEY,
					operation TEXT NOT NULL,
					result_json TEXT NOT NULL,
					created_at INTEGER NOT NULL
				);"""
			]
		}
	]


static func compute_checksum(migration: Dictionary) -> String:
	var joined := "%d:%s\n%s" % [
		int(migration.get("version", 0)),
		String(migration.get("name", "")),
		"\n".join(migration.get("statements", []))
	]
	return joined.sha256_text()


func ensure_migrations_table(store: SQLiteGatewayStore) -> bool:
	_last_error = ""
	var ok := store.execute(
		"""CREATE TABLE IF NOT EXISTS schema_migrations (
			version INTEGER PRIMARY KEY,
			name TEXT NOT NULL,
			checksum TEXT NOT NULL,
			applied_at INTEGER NOT NULL
		);"""
	)
	if not ok:
		_last_error = "Failed creating schema_migrations table: %s" % store.get_last_error()
	return ok


func get_applied_migrations(store: SQLiteGatewayStore) -> Dictionary:
	if not ensure_migrations_table(store):
		return {"ok": false, "error": _last_error}
	var rows := store.query_rows("SELECT version, name, checksum, applied_at FROM schema_migrations ORDER BY version ASC;")
	var applied := {}
	for row in rows:
		applied[int(row["version"])] = row
	return {"ok": true, "applied": applied}


func get_current_version(store: SQLiteGatewayStore) -> int:
	if not ensure_migrations_table(store):
		return -1
	var rows := store.query_rows("SELECT COALESCE(MAX(version), 0) AS max_ver FROM schema_migrations;")
	if rows.is_empty():
		return 0
	return int(rows[0]["max_ver"])


func get_pending_migrations(store: SQLiteGatewayStore, migrations: Array = []) -> Dictionary:
	_last_error = ""
	var source: Array = get_builtin_migrations() if migrations.is_empty() else migrations
	var applied_res := get_applied_migrations(store)
	if not applied_res.get("ok", false):
		return applied_res
	var applied: Dictionary = applied_res["applied"]

	var sorted_source := source.duplicate()
	sorted_source.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a.get("version", 0)) < int(b.get("version", 0))
	)

	var pending: Array[Dictionary] = []
	for m in sorted_source:
		var ver := int(m.get("version", 0))
		if ver <= 0:
			_last_error = "Migration version must be positive (got %d)." % ver
			return {"ok": false, "error": _last_error}
		var expected_checksum := compute_checksum(m)
		if applied.has(ver):
			var recorded_checksum := String(applied[ver]["checksum"])
			if recorded_checksum != expected_checksum:
				_last_error = "Checksum mismatch for applied migration v%d (%s)." % [ver, String(m.get("name", ""))]
				return {"ok": false, "error": _last_error}
		else:
			pending.append(m)

	return {"ok": true, "pending": pending}


func apply_pending(store: SQLiteGatewayStore, migrations: Array = []) -> Dictionary:
	_last_error = ""
	if store == null or not store.is_open():
		_last_error = "Database store must be open before running migrations."
		return {"ok": false, "error": _last_error}

	var pending_res := get_pending_migrations(store, migrations)
	if not pending_res.get("ok", false):
		return pending_res

	var pending: Array = pending_res["pending"]
	var applied_versions: Array[int] = []

	for m in pending:
		var ver := int(m["version"])
		var m_name := String(m["name"])
		var statements: Array = m.get("statements", [])
		var checksum := compute_checksum(m)

		if not store.begin_immediate():
			_last_error = "Failed beginning migration v%d (%s): %s" % [ver, m_name, store.get_last_error()]
			return {"ok": false, "error": _last_error, "applied_versions": applied_versions}

		var failed := false
		for stmt in statements:
			if not store.execute(String(stmt)):
				_last_error = "Migration v%d (%s) statement failed: %s" % [ver, m_name, store.get_last_error()]
				failed = true
				break

		if not failed:
			var rec_ok := store.execute(
				"INSERT INTO schema_migrations (version, name, checksum, applied_at) VALUES (?, ?, ?, ?);",
				[ver, m_name, checksum, Time.get_unix_time_from_system()]
			)
			if not rec_ok:
				_last_error = "Migration v%d (%s) failed recording metadata: %s" % [ver, m_name, store.get_last_error()]
				failed = true

		if failed:
			store.rollback()
			return {"ok": false, "error": _last_error, "applied_versions": applied_versions}

		if not store.commit():
			_last_error = "Migration v%d (%s) commit failed: %s" % [ver, m_name, store.get_last_error()]
			store.rollback()
			return {"ok": false, "error": _last_error, "applied_versions": applied_versions}

		applied_versions.append(ver)

	return {
		"ok": true,
		"applied_count": applied_versions.size(),
		"applied_versions": applied_versions,
		"current_version": get_current_version(store)
	}
