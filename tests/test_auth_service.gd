extends SceneTree
## Verification test for Stage 2.4 account registration, PBKDF2-HMAC-SHA256, and session tokens.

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
	print("=== Stage 2.4 Auth Service Test ===")

	# 1. Verify PBKDF2-HMAC-SHA256 RFC 6070 / NIST vector ("password", "salt", c=4096 -> 32 bytes).
	var dk_test := GatewayAuthService.pbkdf2_hmac_sha256("password", "salt".to_utf8_buffer(), 4096).hex_encode()
	_assert(
		dk_test == "c5e478d59288c841aa530db6845c4c8d962893a001ce4e11a4963873aa98134a",
		"PBKDF2-HMAC-SHA256 vector mismatch: got %s" % dk_test
	)

	var test_dir := OS.get_user_data_dir().path_join("test_stage2_auth_%d" % int(Time.get_unix_time_from_system()))
	_cleanup_tree(test_dir)

	var gw := GatewayPersistence.new()
	var start_res := gw.startup(test_dir, SQLiteGatewayStore.SYNC_FULL, false)
	_assert(start_res.get("ok", false), "Gateway startup failed: %s" % start_res.get("error", ""))

	if gw.is_ready():
		var auth := GatewayAuthService.new(gw)

		# 2. Validation guardrails.
		_assert(not auth.register_account("ab", "ValidPass123").get("ok", true), "Short username must fail.")
		_assert(not auth.register_account("bad user!", "ValidPass123").get("ok", true), "Invalid chars in username must fail.")
		_assert(not auth.register_account("ValidUser", "short").get("ok", true), "Short password must fail.")

		# 3. Account registration and case-insensitive duplicate rejection.
		var t0 := int(Time.get_unix_time_from_system())
		var reg_start := Time.get_ticks_usec()
		var reg1 := auth.register_account("OaklandKing_29", "StrongPass!1929", t0)
		var reg_ms := float(Time.get_ticks_usec() - reg_start) / 1000.0
		print("PBKDF2 (10000 iters) + register tx time: %.2f ms" % reg_ms)

		_assert(reg1.get("ok", false), "Registration failed: %s" % reg1.get("error", ""))
		var acct_id := int(reg1.get("account_id", 0))
		_assert(acct_id > 0, "Expected positive account_id.")

		var dup_reg := auth.register_account("oaklandking_29", "AnotherPass!99", t0)
		_assert(not dup_reg.get("ok", true), "Case-insensitive duplicate username must be rejected.")
		_assert(String(dup_reg.get("code", "")) == "ERR_USERNAME_TAKEN", "Expected ERR_USERNAME_TAKEN.")

		# 4. Authentication checks + token hash verification at rest.
		var bad_pw := auth.authenticate("OaklandKing_29", "WrongPassword!", 3600, t0)
		_assert(not bad_pw.get("ok", true), "Wrong password must fail authentication.")
		_assert(String(bad_pw.get("code", "")) == "ERR_INVALID_CREDENTIALS", "Expected ERR_INVALID_CREDENTIALS.")

		var auth_start := Time.get_ticks_usec()
		var login := auth.authenticate("oaklandking_29", "StrongPass!1929", 300, t0)
		var auth_ms := float(Time.get_ticks_usec() - auth_start) / 1000.0
		print("PBKDF2 (10000 iters) + login tx time: %.2f ms" % auth_ms)

		_assert(login.get("ok", false), "Valid login failed: %s" % login.get("error", ""))
		var raw_token := String(login.get("session_token", ""))
		_assert(raw_token.length() == 64, "Expected 64-char hex session token.")

		# Verify raw token is NOT stored plaintext in SQLite.
		var raw_leak := gw.query_rows("SELECT token_hash FROM account_sessions WHERE token_hash = ?;", [raw_token])
		_assert(raw_leak["rows"].size() == 0, "Raw bearer token must never be stored plaintext in DB.")

		# 5. Token validation, expiry, revocation, and suspension checks.
		var valid_check := auth.validate_session_token(raw_token, t0 + 10)
		_assert(valid_check.get("ok", false), "Valid session token failed check: %s" % valid_check.get("error", ""))
		_assert(int(valid_check.get("account_id", 0)) == acct_id, "Session token account_id mismatch.")

		var expired_check := auth.validate_session_token(raw_token, t0 + 400)
		_assert(not expired_check.get("ok", true) and String(expired_check.get("code", "")) == "ERR_TOKEN_EXPIRED", "Expired token must fail.")

		var rev_res := auth.revoke_session_token(raw_token)
		_assert(rev_res.get("ok", false), "Revoke token failed.")
		var rev_check := auth.validate_session_token(raw_token, t0 + 10)
		_assert(not rev_check.get("ok", true) and String(rev_check.get("code", "")) == "ERR_TOKEN_REVOKED", "Revoked token must fail.")

		# 6. Suspended account rejected on login & token validation.
		var login2 := auth.authenticate("OaklandKing_29", "StrongPass!1929", 300, t0)
		_assert(login2.get("ok", false), "Second login failed.")
		var susp_res := auth.set_account_status(acct_id, "suspended", t0 + 20)
		_assert(susp_res.get("ok", false), "Suspend account failed.")
		_assert(not auth.authenticate("OaklandKing_29", "StrongPass!1929", 300, t0 + 25).get("ok", true), "Suspended account must fail login.")
		_assert(not auth.validate_session_token(String(login2["session_token"]), t0 + 25).get("ok", true), "Suspended account token must fail.")

		_assert(gw.shutdown(false).get("ok", false), "Gateway shutdown failed.")

	_cleanup_tree(test_dir)

	if _failures.is_empty():
		print("STAGE 2.4 AUTH SERVICE TEST PASSED.")
		quit(0)
	else:
		printerr("STAGE 2.4 AUTH SERVICE TEST FAILED (%d failures)." % _failures.size())
		quit(1)
