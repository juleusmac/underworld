class_name GatewayAuthService
extends RefCounted
## Centralized account registration, PBKDF2-HMAC-SHA256 password hashing, and session token auth.

const DEFAULT_PBKDF2_ITERATIONS := 10000
const SALT_BYTES := 16
const TOKEN_BYTES := 32
const MIN_USERNAME_LEN := 3
const MAX_USERNAME_LEN := 24
const MIN_PASSWORD_LEN := 8
const MAX_PASSWORD_LEN := 128

var _persistence: GatewayPersistence = null
var _iterations: int = DEFAULT_PBKDF2_ITERATIONS
var _username_regex: RegEx = RegEx.new()


func _init(persistence: GatewayPersistence, pbkdf2_iterations: int = DEFAULT_PBKDF2_ITERATIONS) -> void:
	_persistence = persistence
	_iterations = maxi(1, pbkdf2_iterations)
	_username_regex.compile("^[A-Za-z0-9_]+$")


static func pbkdf2_hmac_sha256(password: String, salt: PackedByteArray, iterations: int) -> PackedByteArray:
	var password_bytes := password.to_utf8_buffer()
	var hmac := HMACContext.new()

	var block_input := PackedByteArray()
	block_input.append_array(salt)
	block_input.append(0)
	block_input.append(0)
	block_input.append(0)
	block_input.append(1)

	hmac.start(HashingContext.HASH_SHA256, password_bytes)
	hmac.update(block_input)
	var u: PackedByteArray = hmac.finish()
	var t: PackedByteArray = u.duplicate()

	for _i: int in range(1, iterations):
		hmac.start(HashingContext.HASH_SHA256, password_bytes)
		hmac.update(u)
		u = hmac.finish()
		for b: int in range(t.size()):
			t[b] = t[b] ^ u[b]

	return t


static func constant_time_equals(a: PackedByteArray, b: PackedByteArray) -> bool:
	if a.size() != b.size():
		return false
	var diff := 0
	for i: int in range(a.size()):
		diff = diff | (a[i] ^ b[i])
	return diff == 0


func validate_username(raw_username: String) -> Dictionary:
	var clean := raw_username.strip_edges()
	if clean.length() < MIN_USERNAME_LEN or clean.length() > MAX_USERNAME_LEN:
		return {"ok": false, "error": "Username must be %d-%d characters." % [MIN_USERNAME_LEN, MAX_USERNAME_LEN]}
	if _username_regex.search(clean) == null:
		return {"ok": false, "error": "Username may only contain letters, digits, and underscores."}
	return {"ok": true, "username": clean, "username_norm": clean.to_lower()}


static func validate_password(password: String) -> Dictionary:
	if password.length() < MIN_PASSWORD_LEN or password.length() > MAX_PASSWORD_LEN:
		return {"ok": false, "error": "Password must be %d-%d characters." % [MIN_PASSWORD_LEN, MAX_PASSWORD_LEN]}
	if password.strip_edges().is_empty():
		return {"ok": false, "error": "Password cannot be whitespace only."}
	return {"ok": true}


func register_account(username: String, password: String, now_ts: int = -1, request_id: String = "") -> Dictionary:
	if _persistence == null or not _persistence.is_ready():
		return {"ok": false, "error": "Gateway persistence is not ready."}

	var u_check := validate_username(username)
	if not u_check.get("ok", false):
		return u_check

	var p_check := validate_password(password)
	if not p_check.get("ok", false):
		return p_check

	var clean_user := String(u_check["username"])
	var norm_user := String(u_check["username_norm"])
	var crypto := Crypto.new()
	var salt := crypto.generate_random_bytes(SALT_BYTES)
	var dk := pbkdf2_hmac_sha256(password, salt, _iterations)
	var salt_hex := salt.hex_encode()
	var hash_hex := dk.hex_encode()
	var ts := now_ts if now_ts >= 0 else int(Time.get_unix_time_from_system())

	return _persistence.execute_write("register_account", func(store: SQLiteGatewayStore) -> Dictionary:
		var existing := store.query_rows("SELECT id FROM accounts WHERE username_norm = ?;", [norm_user])
		if not store.get_last_error().is_empty():
			return {"ok": false, "error": store.get_last_error()}
		if not existing.is_empty():
			return {"ok": false, "code": "ERR_USERNAME_TAKEN", "error": "Username already exists."}

		var ins_ok := store.execute(
			"INSERT INTO accounts (username, username_norm, password_salt, password_hash, hash_iterations, status, created_at, updated_at) VALUES (?, ?, ?, ?, ?, 'active', ?, ?);",
			[clean_user, norm_user, salt_hex, hash_hex, _iterations, ts, ts]
		)
		if not ins_ok:
			return {"ok": false, "error": store.get_last_error()}

		var id_rows := store.query_rows("SELECT id FROM accounts WHERE username_norm = ?;", [norm_user])
		if id_rows.is_empty():
			return {"ok": false, "error": "Failed reading created account ID."}

		return {
			"ok": true,
			"account_id": int(id_rows[0]["id"]),
			"username": clean_user,
			"status": "active",
			"created_at": ts
		}
	, request_id)


func authenticate(username: String, password: String, ttl_seconds: int = 3600, now_ts: int = -1) -> Dictionary:
	if _persistence == null or not _persistence.is_ready():
		return {"ok": false, "error": "Gateway persistence is not ready."}

	var u_check := validate_username(username)
	if not u_check.get("ok", false):
		return {"ok": false, "code": "ERR_INVALID_CREDENTIALS", "error": "Invalid username or password."}
	if password.is_empty():
		return {"ok": false, "code": "ERR_INVALID_CREDENTIALS", "error": "Invalid username or password."}

	var norm_user := String(u_check["username_norm"])
	var acct_res := _persistence.query_rows(
		"SELECT id, username, password_salt, password_hash, hash_iterations, status FROM accounts WHERE username_norm = ?;",
		[norm_user]
	)
	if not acct_res.get("ok", false):
		return {"ok": false, "error": String(acct_res.get("error", "Account lookup failed."))}

	var rows: Array = acct_res["rows"]
	if rows.is_empty():
		return {"ok": false, "code": "ERR_INVALID_CREDENTIALS", "error": "Invalid username or password."}

	var acct: Dictionary = rows[0]
	var salt_bytes := String(acct["password_salt"]).hex_decode()
	var expected_hash := String(acct["password_hash"]).hex_decode()
	var iters := int(acct["hash_iterations"])
	var candidate_hash := pbkdf2_hmac_sha256(password, salt_bytes, iters)

	if not constant_time_equals(candidate_hash, expected_hash):
		return {"ok": false, "code": "ERR_INVALID_CREDENTIALS", "error": "Invalid username or password."}

	var status := String(acct["status"])
	if status != "active":
		return {"ok": false, "code": "ERR_ACCOUNT_DISABLED", "error": "Account status is '%s'." % status}

	var account_id := int(acct["id"])
	var acct_username := String(acct["username"])
	var ts := now_ts if now_ts >= 0 else int(Time.get_unix_time_from_system())
	var expires_at := ts + maxi(60, ttl_seconds)
	var raw_token := Crypto.new().generate_random_bytes(TOKEN_BYTES).hex_encode()
	var token_hash := raw_token.sha256_text()

	var tx := _persistence.execute_write("create_account_session", func(store: SQLiteGatewayStore) -> Dictionary:
		var del_ok := store.execute("DELETE FROM account_sessions WHERE account_id = ? AND (expires_at <= ? OR revoked = 1);", [account_id, ts])
		if not del_ok:
			return {"ok": false, "error": store.get_last_error()}
		var ins_ok := store.execute(
			"INSERT INTO account_sessions (token_hash, account_id, created_at, expires_at, revoked) VALUES (?, ?, ?, ?, 0);",
			[token_hash, account_id, ts, expires_at]
		)
		if not ins_ok:
			return {"ok": false, "error": store.get_last_error()}
		return {"ok": true}
	)
	if not tx.get("ok", false):
		return tx

	return {
		"ok": true,
		"account_id": account_id,
		"username": acct_username,
		"session_token": raw_token,
		"expires_at": expires_at
	}


func validate_session_token(raw_token: String, now_ts: int = -1) -> Dictionary:
	if _persistence == null or not _persistence.is_ready():
		return {"ok": false, "error": "Gateway persistence is not ready."}

	var clean_token := raw_token.strip_edges()
	if clean_token.is_empty():
		return {"ok": false, "code": "ERR_INVALID_TOKEN", "error": "Session token is required."}

	var token_hash := clean_token.sha256_text()
	var ts := now_ts if now_ts >= 0 else int(Time.get_unix_time_from_system())
	var q := _persistence.query_rows(
		"""SELECT s.account_id, s.expires_at, s.revoked, a.username, a.status
		FROM account_sessions s
		JOIN accounts a ON a.id = s.account_id
		WHERE s.token_hash = ?;""",
		[token_hash]
	)
	if not q.get("ok", false):
		return {"ok": false, "error": String(q.get("error", "Session lookup failed."))}

	var rows: Array = q["rows"]
	if rows.is_empty():
		return {"ok": false, "code": "ERR_INVALID_TOKEN", "error": "Invalid session token."}

	var row: Dictionary = rows[0]
	if int(row["revoked"]) != 0:
		return {"ok": false, "code": "ERR_TOKEN_REVOKED", "error": "Session token has been revoked."}
	if int(row["expires_at"]) <= ts:
		return {"ok": false, "code": "ERR_TOKEN_EXPIRED", "error": "Session token expired."}
	if String(row["status"]) != "active":
		return {"ok": false, "code": "ERR_ACCOUNT_DISABLED", "error": "Account is not active."}

	return {
		"ok": true,
		"account_id": int(row["account_id"]),
		"username": String(row["username"]),
		"expires_at": int(row["expires_at"])
	}


func revoke_session_token(raw_token: String) -> Dictionary:
	if _persistence == null or not _persistence.is_ready():
		return {"ok": false, "error": "Gateway persistence is not ready."}
	var clean_token := raw_token.strip_edges()
	if clean_token.is_empty():
		return {"ok": false, "error": "Session token is required."}
	var token_hash := clean_token.sha256_text()
	return _persistence.execute_write("revoke_account_session", func(store: SQLiteGatewayStore) -> Dictionary:
		var ok := store.execute("UPDATE account_sessions SET revoked = 1 WHERE token_hash = ?;", [token_hash])
		return {"ok": ok, "error": store.get_last_error()}
	)


func set_account_status(account_id: int, status: String, now_ts: int = -1) -> Dictionary:
	if _persistence == null or not _persistence.is_ready():
		return {"ok": false, "error": "Gateway persistence is not ready."}
	if status not in ["active", "suspended", "banned"]:
		return {"ok": false, "error": "Unsupported account status: %s" % status}
	var ts := now_ts if now_ts >= 0 else int(Time.get_unix_time_from_system())
	return _persistence.execute_write("set_account_status", func(store: SQLiteGatewayStore) -> Dictionary:
		var ok := store.execute("UPDATE accounts SET status = ?, updated_at = ? WHERE id = ?;", [status, ts, account_id])
		if not ok:
			return {"ok": false, "error": store.get_last_error()}
		if status != "active":
			store.execute("UPDATE account_sessions SET revoked = 1 WHERE account_id = ?;", [account_id])
		return {"ok": true, "account_id": account_id, "status": status}
	)
