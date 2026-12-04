extends SceneTree
## Verification test for Stage 2.5 character creation, dual-city persistence, session locks, and anti-duplicate login.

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
	print("=== Stage 2.5 Characters & Session Locking Test ===")
	var test_dir := OS.get_user_data_dir().path_join("test_stage2_chars_sessions_%d" % int(Time.get_unix_time_from_system()))
	_cleanup_tree(test_dir)

	var gw := GatewayPersistence.new()
	var start_res := gw.startup(test_dir, SQLiteGatewayStore.SYNC_FULL, false)
	_assert(start_res.get("ok", false), "Gateway startup failed: %s" % start_res.get("error", ""))

	if gw.is_ready():
		var auth := GatewayAuthService.new(gw, 1000) # fast iterations for multi-user session test
		var chars := GatewayCharacterService.new(gw)
		var sessions := GatewaySessionService.new(gw)
		var t0 := 1796400000

		# Register 3 test accounts.
		var r1 := auth.register_account("PlayerOne", "Password!111", t0)
		var r2 := auth.register_account("PlayerTwo", "Password!222", t0)
		var r3 := auth.register_account("PlayerThree", "Password!333", t0)
		_assert(r1.get("ok", false) and r2.get("ok", false) and r3.get("ok", false), "Account registrations failed.")
		var a1 := int(r1["account_id"])
		var a2 := int(r2["account_id"])
		var a3 := int(r3["account_id"])

		# 1. Topology guardrails & character creation.
		var bad_shard := chars.create_character(a1, "BadShardChar", "oakland_only_shard", "oakland", {}, t0)
		_assert(not bad_shard.get("ok", true), "Non-official shard must be rejected.")
		var bad_city := chars.create_character(a1, "BadCityChar", "shard_01", "nyc", {}, t0)
		_assert(not bad_city.get("ok", true), "Invalid city must be rejected.")

		var c1_res := chars.create_character(a1, "Jimmy_1929", "shard_01", "oakland", {"hat": "fedora"}, t0)
		_assert(c1_res.get("ok", false), "Character 1 creation failed: %s" % c1_res.get("error", ""))
		var c1: Dictionary = c1_res["character"]
		var c1_id := int(c1["id"])
		_assert(String(c1["shard_id"]) == "shard_01", "Expected shard_01.")
		_assert(String(c1["current_city_id"]) == "oakland", "Expected oakland starting city.")
		_assert(String(c1["career_id"]) == "" and String(c1["career_rank_key"]) == "", "Undecided career fields must stay empty.")
		var c1_cities: Dictionary = c1["city_states"]
		_assert(c1_cities.has("oakland") and c1_cities.has("chicago"), "Character must persist both oakland and chicago city states inside shard.")

		# Duplicate name rejected; second character on same account allowed; cap at 4 enforced.
		var dup_name := chars.create_character(a2, "jimmy_1929", "shard_01", "chicago", {}, t0)
		_assert(not dup_name.get("ok", true), "Duplicate character name must fail.")

		var c1_alt := chars.create_character(a1, "Jimmy_Alt", "shard_02", "chicago", {}, t0)
		_assert(c1_alt.get("ok", false), "Second character creation failed.")
		var c1_alt_id := int(c1_alt["character"]["id"])

		_assert(chars.create_character(a1, "Jimmy_Slot3", "shard_01", "oakland", {}, t0).get("ok", false), "Slot 3 failed.")
		_assert(chars.create_character(a1, "Jimmy_Slot4", "shard_02", "chicago", {}, t0).get("ok", false), "Slot 4 failed.")
		var slot5 := chars.create_character(a1, "Jimmy_Slot5", "shard_01", "oakland", {}, t0)
		_assert(not slot5.get("ok", true) and String(slot5.get("code", "")) == "ERR_CHARACTER_LIMIT", "Character cap of 4 must be enforced.")

		var c2_id := int(chars.create_character(a2, "ChicagoVic", "shard_01", "chicago", {}, t0)["character"]["id"])
		var c3_id := int(chars.create_character(a3, "OaklandSal", "shard_01", "oakland", {}, t0)["character"]["id"])

		# 2. Join ticket request + claim + single-use replay rejection + duplicate login rejection.
		var bad_dest_ticket := sessions.request_join_ticket(a1, c1_id, "shard_01", "chicago", 30, t0)
		_assert(not bad_dest_ticket.get("ok", true), "Cannot request ticket for Chicago while character is persisted in Oakland.")

		var t1 := sessions.request_join_ticket(a1, c1_id, "shard_01", "oakland", 30, t0)
		_assert(t1.get("ok", false), "Join ticket request failed: %s" % t1.get("error", ""))
		var ticket1 := String(t1["join_ticket"])

		# Wrong city process cannot claim Oakland ticket.
		var wrong_city_claim := sessions.claim_join_ticket(ticket1, "shard_01", "chicago", 45, t0 + 1)
		_assert(not wrong_city_claim.get("ok", true), "Chicago city process must not claim Oakland ticket.")

		var claim1 := sessions.claim_join_ticket(ticket1, "shard_01", "oakland", 45, t0 + 2)
		_assert(claim1.get("ok", false), "Valid claim failed: %s" % claim1.get("error", ""))
		var lease1 := String(claim1["lease_id"])

		# Single-use ticket cannot be claimed a second time.
		var replay_claim := sessions.claim_join_ticket(ticket1, "shard_01", "oakland", 45, t0 + 3)
		_assert(not replay_claim.get("ok", true), "Reused join ticket must be rejected.")

		# Duplicate login on SAME character rejected.
		var dup_char_login := sessions.request_join_ticket(a1, c1_id, "shard_01", "oakland", 30, t0 + 4)
		_assert(not dup_char_login.get("ok", true) and String(dup_char_login.get("code", "")) == "ERR_DUPLICATE_LOGIN", "Duplicate login on same character must fail.")

		# Duplicate login on DIFFERENT character of SAME account rejected.
		var dup_acct_login := sessions.request_join_ticket(a1, c1_alt_id, "shard_02", "chicago", 30, t0 + 4)
		_assert(not dup_acct_login.get("ok", true) and String(dup_acct_login.get("code", "")) == "ERR_DUPLICATE_LOGIN", "Same account logging into two shards simultaneously must fail.")

		# 3. Shard capacity cap check (simulated cap=2 on shard_01 while allowing Chicago + Oakland within shard_01).
		var t2 := sessions.request_join_ticket(a2, c2_id, "shard_01", "chicago", 30, t0 + 5, 2)
		_assert(t2.get("ok", false), "Second player on shard_01 (Chicago) should fit under cap=2.")
		var claim2 := sessions.claim_join_ticket(String(t2["join_ticket"]), "shard_01", "chicago", 45, t0 + 6)
		_assert(claim2.get("ok", false), "Claim 2 failed.")

		var t3_full := sessions.request_join_ticket(a3, c3_id, "shard_01", "oakland", 30, t0 + 7, 2)
		_assert(not t3_full.get("ok", true) and String(t3_full.get("code", "")) == "ERR_SHARD_FULL", "Shard cap enforcement must reject 3rd player when cap=2.")

		# 4. Authoritative checkpoint commit + economy balance safety.
		var bad_debit := chars.commit_character_checkpoint(c1_id, lease1, "oakland", {"delta_cash_cents": -500}, t0 + 10, "req_bad_debit")
		_assert(not bad_debit.get("ok", true) and String(bad_debit.get("code", "")) == "ERR_INSUFFICIENT_CASH", "Negative cash balance must fail.")

		var cp_oak := chars.commit_character_checkpoint(
			c1_id,
			lease1,
			"oakland",
			{"pos_x": 12.5, "pos_y": 0.0, "pos_z": -4.25, "heat_level": 3, "delta_cash_cents": 25000, "ledger_reason": "seed_test"},
			t0 + 11,
			"req_oak_cp_1"
		)
		_assert(cp_oak.get("ok", false), "Oakland checkpoint failed: %s" % cp_oak.get("error", ""))
		_assert(int(cp_oak["character"]["cash_cents"]) == 25000, "Expected cash_cents=25000.")

		# 5. Intra-shard city transfer: Oakland -> Chicago inside shard_01.
		var xfer := sessions.begin_intra_shard_city_transfer(
			c1_id,
			lease1,
			"oakland",
			"chicago",
			{"pos_x": 20.0, "pos_z": 10.0, "delta_bank_cents": 10000, "ledger_reason": "transfer_bonus_test"},
			30,
			t0 + 15,
			"req_xfer_oak_chi_1"
		)
		_assert(xfer.get("ok", false), "Oakland->Chicago intra-shard transfer failed: %s" % xfer.get("error", ""))
		_assert(String(xfer["shard_id"]) == "shard_01" and String(xfer["to_city_id"]) == "chicago", "Transfer destination mismatch.")

		# Old Oakland checkpoint must fail while transferring.
		var stale_oak_cp := chars.commit_character_checkpoint(c1_id, lease1, "oakland", {"pos_x": 99.0}, t0 + 16)
		_assert(not stale_oak_cp.get("ok", true), "Transferred character cannot checkpoint in old city.")

		var claim_chi := sessions.claim_join_ticket(String(xfer["join_ticket"]), "shard_01", "chicago", 45, t0 + 17)
		_assert(claim_chi.get("ok", false), "Claim in Chicago after transfer failed: %s" % claim_chi.get("error", ""))
		var chi_char: Dictionary = claim_chi["character"]
		_assert(String(chi_char["current_city_id"]) == "chicago", "Character city must now be chicago.")
		_assert(int(chi_char["cash_cents"]) == 25000 and int(chi_char["bank_cents"]) == 10000, "Global wallet must persist across intra-shard city transfer.")
		_assert(is_equal_approx(float(chi_char["city_states"]["oakland"]["pos_x"]), 20.0), "Oakland position before transfer must persist.")

		# 6. Heartbeat renewal, graceful release, and crash timeout recovery.
		var hb := sessions.renew_heartbeat(lease1, "shard_01", "chicago", 45, t0 + 20)
		_assert(hb.get("ok", false), "Heartbeat renewal failed: %s" % hb.get("error", ""))

		var rel := sessions.release_lease(c1_id, lease1, {"pos_x": 5.0, "pos_z": 7.0}, t0 + 25, "req_rel_1")
		_assert(rel.get("ok", false), "Graceful release failed: %s" % rel.get("error", ""))

		# After release, account a1 can log in cleanly on alt character in shard_02.
		var alt_ticket := sessions.request_join_ticket(a1, c1_alt_id, "shard_02", "chicago", 30, t0 + 26)
		_assert(alt_ticket.get("ok", false), "Login after release must succeed: %s" % alt_ticket.get("error", ""))
		var alt_claim := sessions.claim_join_ticket(String(alt_ticket["join_ticket"]), "shard_02", "chicago", 45, t0 + 27)
		_assert(alt_claim.get("ok", false), "Alt claim failed.")

		# Simulate crash expiry: advance clock past lease TTL (t0 + 27 + 45 = t0 + 72) and sweep stale leases.
		var sweep := sessions.sweep_expired_leases(t0 + 100)
		_assert(sweep.get("ok", false) and int(sweep.get("cleared_leases", 0)) == 2, "Expected 2 expired leases cleared, got %s" % str(sweep))

		# Verify persistence across full Gateway shutdown + restart.
		_assert(gw.shutdown(true).get("ok", false), "Gateway shutdown failed.")
		var gw2 := GatewayPersistence.new()
		_assert(gw2.startup(test_dir, SQLiteGatewayStore.SYNC_FULL, false).get("ok", false), "Gateway restart failed.")
		var chars2 := GatewayCharacterService.new(gw2)
		var listed := chars2.list_characters(a1)
		_assert(listed.get("ok", false) and listed["characters"].size() == 4, "Expected 4 persisted characters after restart.")
		var snap := chars2.get_character_snapshot(c1_id)
		_assert(snap.get("ok", false), "Snapshot after restart failed.")
		_assert(String(snap["character"]["current_city_id"]) == "chicago", "Persisted current_city_id must remain chicago after restart.")
		_assert(is_equal_approx(float(snap["character"]["city_states"]["chicago"]["pos_x"]), 5.0), "Persisted Chicago pos_x mismatch after restart.")
		_assert(gw2.shutdown(false).get("ok", false), "Second shutdown failed.")

	_cleanup_tree(test_dir)

	if _failures.is_empty():
		print("STAGE 2.5 CHARACTERS & SESSION LOCKING TEST PASSED.")
		quit(0)
	else:
		printerr("STAGE 2.5 CHARACTERS & SESSION LOCKING TEST FAILED (%d failures)." % _failures.size())
		quit(1)
