extends SceneTree
## Verification test for Stage 3 Checkpoint 3: City registration, heartbeat, disconnect, reconnect, and session safety.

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


func _pick_free_port(start_port: int = 17300) -> int:
	for port: int in range(start_port, start_port + 80):
		var probe := TCPServer.new()
		if probe.listen(port, "127.0.0.1") == OK:
			probe.stop()
			return port
	return start_port


func _make_city_node(
	shard_id: String,
	city_id: String,
	city_port: int,
	gw_port: int,
	secret: String,
	instance_id: String,
	gw: GatewayServer
) -> CityNodeController:
	var node := CityNodeController.new(
		shard_id, city_id, "127.0.0.1", city_port, "127.0.0.1", gw_port, secret, instance_id, 5
	)
	node.set_pump_callback(func() -> void:
		gw.poll_network()
	)
	return node


func _run() -> void:
	print("=== Stage 3 Checkpoint 3: City Registration, Heartbeat & Disconnect Test ===")
	var test_dir := OS.get_user_data_dir().path_join("test_stage3_cp3_city_reg_%d" % int(Time.get_unix_time_from_system()))
	_cleanup_tree(test_dir)

	var gw_port := _pick_free_port(17300)
	var secret := "underworld_internal_test_secret_1929"
	var cfg := GatewayConfig.new()
	cfg.db_dir = test_dir
	cfg.listen_port = gw_port
	cfg.pbkdf2_iterations = 1000
	cfg.internal_secret = secret
	cfg.city_heartbeat_timeout_sec = 10
	cfg.create_shutdown_backup = false

	var gw := GatewayServer.new()
	_assert(gw.startup(cfg).get("ok", false), "Gateway startup failed: %s" % gw.get_last_error())

	if gw.is_ready():
		var t0 := int(Time.get_unix_time_from_system())

		# 1. Unauthorized city registration rejection (missing/wrong secret).
		var unauth_node := _make_city_node("shard_01", "oakland", 7201, gw_port, "wrong_secret", "rogue_oak", gw)
		var unauth_res := unauth_node.connect_and_register(t0)
		_assert(not unauth_res.get("ok", true) and String(unauth_res.get("code", "")) == "ERR_UNAUTHORIZED_CITY", "Unauthorized city secret must be rejected.")

		# 2. Invalid shard and invalid city rejection.
		var bad_shard_node := _make_city_node("oakland_only", "oakland", 7202, gw_port, secret, "bad_s", gw)
		_assert(not bad_shard_node.connect_and_register(t0).get("ok", true), "Invalid shard_id must fail.")

		var bad_city_node := _make_city_node("shard_01", "detroit", 7203, gw_port, secret, "bad_c", gw)
		_assert(not bad_city_node.connect_and_register(t0).get("ok", true), "Invalid city_id must fail.")

		# 3. Oakland & Chicago registration on BOTH official shards (shard_01 and shard_02).
		var oak_s1 := _make_city_node("shard_01", "oakland", 7211, gw_port, secret, "s1_oak", gw)
		var chi_s1 := _make_city_node("shard_01", "chicago", 7212, gw_port, secret, "s1_chi", gw)
		var oak_s2 := _make_city_node("shard_02", "oakland", 7221, gw_port, secret, "s2_oak", gw)
		var chi_s2 := _make_city_node("shard_02", "chicago", 7222, gw_port, secret, "s2_chi", gw)

		_assert(oak_s1.connect_and_register(t0).get("ok", false), "shard_01/oakland registration failed.")
		_assert(chi_s1.connect_and_register(t0).get("ok", false), "shard_01/chicago registration failed.")
		_assert(oak_s2.connect_and_register(t0).get("ok", false), "shard_02/oakland registration failed.")
		_assert(chi_s2.connect_and_register(t0).get("ok", false), "shard_02/chicago registration failed.")
		_assert(gw.get_city_registry().get_online_city_count() == 4, "Expected all 4 city nodes ONLINE.")

		# Verify list_shards shows 2 official shards, 100 cap per shard, both cities online in each.
		var shards_resp := gw.handle_request(GatewayProtocol.make_request(GatewayProtocol.MSG_LIST_SHARDS))
		_assert(shards_resp.get("ok", false), "list_shards failed.")
		var shard_list: Array = shards_resp["data"]["shards"]
		_assert(shard_list.size() == 2, "Expected 2 official shards.")
		for s_var: Variant in shard_list:
			var s: Dictionary = s_var as Dictionary
			_assert(int(s["player_cap"]) == 100, "Shard cap must be 100 per official shard.")
			_assert(int(s["online_cities"]) == 2, "Each official shard must have 2 online cities.")
			_assert(bool(s["cities"]["oakland"]["available"]) and bool(s["cities"]["chicago"]["available"]), "Both Oakland & Chicago must be available in shard.")

		# 4. Duplicate registration rejection while node is ONLINE.
		var dup_oak := _make_city_node("shard_01", "oakland", 7299, gw_port, secret, "dup_oak", gw)
		var dup_res := dup_oak.connect_and_register(t0 + 1)
		_assert(not dup_res.get("ok", true) and String(dup_res.get("code", "")) == "ERR_DUPLICATE_CITY_REGISTRATION", "Duplicate ONLINE city registration must be rejected.")

		# 5. Heartbeat renewal across Oakland + Chicago.
		var hb1 := oak_s1.tick(12, t0 + 6)
		var hb2 := chi_s1.tick(8, t0 + 6)
		_assert(hb1.get("ok", false) and bool(hb1.get("heartbeat_sent", false)), "Oakland heartbeat renewal failed.")
		_assert(hb2.get("ok", false) and bool(hb2.get("heartbeat_sent", false)), "Chicago heartbeat renewal failed.")
		var s1_summary := gw.get_city_registry().get_shard_summary("shard_01")
		_assert(int(s1_summary["reported_city_players"]) == 20, "Shard 1 reported players should combine Oakland (12) + Chicago (8) = 20.")

		# 6. Create authenticated player + active Oakland session + authoritative state to verify safety during disconnects.
		var auth := gw.get_auth_service()
		var chars := gw.get_character_service()
		var sessions := gw.get_session_service()
		var reg_a := auth.register_account("OakWalker", "Pass!1929", t0)
		var reg_b := auth.register_account("NewJoiner", "Pass!1929", t0)
		var acct_a := int(reg_a["account_id"])
		var acct_b := int(reg_b["account_id"])
		var char_a := int(chars.create_character(acct_a, "Al_Capone_Test", "shard_01", "oakland", {}, t0)["character"]["id"])
		var char_b := int(chars.create_character(acct_b, "WaitJoiner", "shard_01", "oakland", {}, t0)["character"]["id"])

		var jt_a := sessions.request_join_ticket(acct_a, char_a, "shard_01", "oakland", 30, t0)
		_assert(jt_a.get("ok", false), "Join ticket for active Oakland player failed: %s" % jt_a.get("error", ""))
		var claim_a := sessions.claim_join_ticket(String(jt_a["join_ticket"]), "shard_01", "oakland", 120, t0 + 1)
		_assert(claim_a.get("ok", false), "Claim for active Oakland player failed.")
		var lease_a := String(claim_a["lease_id"])
		var cp_a := chars.commit_character_checkpoint(
			char_a, lease_a, "oakland", {"pos_x": 42.0, "delta_cash_cents": 50000, "ledger_reason": "cp3_test"}, t0 + 2, "req_cp3_seed"
		)
		_assert(cp_a.get("ok", false), "Authoritative checkpoint failed.")

		# 7. Unexpected city TCP disconnect marks city DISCONNECTED, blocks new joins, preserves existing session & state.
		oak_s1.simulate_unexpected_disconnect()
		gw.poll_network(t0 + 7)
		_assert(not gw.get_city_registry().is_city_available("shard_01", "oakland"), "Disconnected Oakland node must be marked unavailable.")
		var oak_info := gw.get_city_registry().get_node_info("shard_01", "oakland")
		_assert(String(oak_info["state_name"]) == "DISCONNECTED", "Expected DISCONNECTED state after TCP drop.")

		var blocked_join := sessions.request_join_ticket(acct_b, char_b, "shard_01", "oakland", 30, t0 + 8)
		_assert(not blocked_join.get("ok", true) and String(blocked_join.get("code", "")) == "ERR_CITY_UNAVAILABLE", "Disconnected city must reject new player join assignments.")

		# Verify existing player's authoritative lease and persisted cash/pos remain intact in SQLite!
		var pop_res := sessions.get_shard_population("shard_01", t0 + 8)
		_assert(int(pop_res.get("active_count", 0)) == 1, "Existing player session lease must remain preserved during city disconnect.")
		var snap_a := chars.get_character_snapshot(char_a)
		_assert(int(snap_a["character"]["cash_cents"]) == 50000, "Authoritative wallet must remain intact.")

		# 8. Safe city reconnect & recovery without overwriting authoritative state.
		var reconn_res := oak_s1.reconnect(t0 + 9)
		_assert(reconn_res.get("ok", false), "Oakland reconnect failed: %s" % reconn_res.get("error", ""))
		_assert(bool(reconn_res["data"]["node"]["reconnected"]), "Expected reconnected=true.")
		_assert(int(reconn_res["data"]["node"]["reconnect_count"]) == 1, "Expected reconnect_count=1.")
		_assert(gw.get_city_registry().is_city_available("shard_01", "oakland"), "Reconnected Oakland must be available again.")

		# Authoritative state in SQLite must NOT be overwritten by reconnect!
		var snap_after_reconn := chars.get_character_snapshot(char_a)
		_assert(int(snap_after_reconn["character"]["cash_cents"]) == 50000, "Reconnecting city must never overwrite authoritative cash.")
		_assert(is_equal_approx(float(snap_after_reconn["character"]["city_states"]["oakland"]["pos_x"]), 42.0), "Reconnecting city must never overwrite authoritative pos_x.")

		# 9. Missed heartbeat detection marks city STALE and blocks new joins; heartbeat from STALE node requires re-registration.
		var maint := gw.tick_maintenance(t0 + 25) # 25 - 9 = 16s > 10s timeout (chi_s1, oak_s2, chi_s2, oak_s1 all timed out)
		_assert(maint.get("ok", false) and maint["timed_out_cities"].size() == 4, "Expected all 4 nodes timed out after missed heartbeats.")
		_assert(not gw.get_city_registry().is_city_available("shard_01", "oakland"), "STALE Oakland must not be available.")

		var stale_hb := oak_s1.tick(1, t0 + 26)
		_assert(not stale_hb.get("ok", true) and bool(stale_hb.get("needs_reconnect", false)), "Heartbeat from STALE node must require re-registration.")
		var blocked_stale_join := sessions.request_join_ticket(acct_b, char_b, "shard_01", "oakland", 30, t0 + 26)
		_assert(not blocked_stale_join.get("ok", true) and String(blocked_stale_join.get("code", "")) == "ERR_CITY_UNAVAILABLE", "STALE city must reject new player join assignments.")

		# Reconnect Oakland & Chicago cleanly.
		_assert(oak_s1.reconnect(t0 + 27).get("ok", false), "Oakland reconnect after STALE failed.")
		_assert(chi_s1.reconnect(t0 + 27).get("ok", false), "Chicago reconnect after STALE failed.")

		# 10. Gateway restart behavior: city registry clears cleanly while SQLite sessions/data survive and cities re-register.
		_assert(gw.shutdown().get("ok", false), "Gateway shutdown failed.")
		_assert(not gw.is_ready(), "Gateway must not be ready after shutdown.")

		# Existing city controllers detect dead Gateway socket on tick.
		var dead_gw_tick := oak_s1.tick(0, t0 + 35)
		_assert(not dead_gw_tick.get("ok", true) and bool(dead_gw_tick.get("needs_reconnect", false)), "City tick must detect Gateway shutdown.")

		var gw2 := GatewayServer.new()
		cfg.listen_port = _pick_free_port(17400)
		_assert(gw2.startup(cfg).get("ok", false), "Gateway restart failed: %s" % gw2.get_last_error())
		_assert(gw2.get_city_registry().get_online_city_count() == 0, "Restarted Gateway must require fresh city registrations.")

		# Non-expired SQLite state & valid lease survived Gateway restart!
		var snap_restart := gw2.get_character_service().get_character_snapshot(char_a)
		_assert(snap_restart.get("ok", false) and int(snap_restart["character"]["cash_cents"]) == 50000, "SQLite character state must survive Gateway restart.")
		var pop_restart := gw2.get_session_service().get_shard_population("shard_01", t0 + 36)
		_assert(int(pop_restart.get("active_count", 0)) == 1, "Non-expired lease must survive Gateway restart.")

		# Cities point at restarted Gateway port and re-register cleanly.
		oak_s1.gateway_port = cfg.listen_port
		oak_s1.set_pump_callback(func() -> void: gw2.poll_network())
		chi_s1.gateway_port = cfg.listen_port
		chi_s1.set_pump_callback(func() -> void: gw2.poll_network())
		_assert(oak_s1.reconnect(t0 + 36).get("ok", false), "Oakland failed re-registering after Gateway restart.")
		_assert(chi_s1.reconnect(t0 + 36).get("ok", false), "Chicago failed re-registering after Gateway restart.")
		_assert(gw2.get_city_registry().get_online_city_count() == 2, "Expected 2 online cities after reconnect.")

		# Clean unregister & shutdown.
		_assert(oak_s1.shutdown().get("ok", false), "Oakland clean unregister failed.")
		_assert(chi_s1.shutdown().get("ok", false), "Chicago clean unregister failed.")
		_assert(not gw2.get_city_registry().is_city_available("shard_01", "oakland"), "Unregistered Oakland must be unavailable.")
		_assert(gw2.shutdown().get("ok", false), "Second Gateway shutdown failed.")

	_cleanup_tree(test_dir)

	if _failures.is_empty():
		print("STAGE 3 CHECKPOINT 3 CITY REGISTRATION TEST PASSED.")
		quit(0)
	else:
		printerr("STAGE 3 CHECKPOINT 3 CITY REGISTRATION TEST FAILED (%d failures)." % _failures.size())
		quit(1)
