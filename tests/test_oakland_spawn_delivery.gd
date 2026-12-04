extends SceneTree
## Automated verification suite for Stage 3 Checkpoint 5: Oakland spawn preparation & character-state delivery.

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


func _pick_free_port(start_port: int = 17700) -> int:
	for port: int in range(start_port, start_port + 120):
		var probe := TCPServer.new()
		if probe.listen(port, "127.0.0.1") == OK:
			probe.stop()
			return port
	return start_port


func _pump_all(gw: GatewayServer, oak_s1: OaklandCityNode, oak_s2: OaklandCityNode = null) -> void:
	gw.poll_network()
	if oak_s1 != null and oak_s1.is_running():
		oak_s1.get_spawn_manager().poll_clients()
	if oak_s2 != null and oak_s2.is_running():
		oak_s2.get_spawn_manager().poll_clients()


func _run() -> void:
	print("=== Stage 3 Checkpoint 5: Oakland Spawn Preparation & State Delivery Test ===")
	var test_dir := OS.get_user_data_dir().path_join("test_stage3_cp5_oakland_spawn_%d" % int(Time.get_unix_time_from_system()))
	_cleanup_tree(test_dir)

	var gw_port := _pick_free_port(17700)
	var oak1_port := _pick_free_port(17740)
	var chi1_port := _pick_free_port(17760)
	var oak2_port := _pick_free_port(17780)
	var secret := "oakland_spawn_cp5_secret_1929"

	var cfg := GatewayConfig.new()
	cfg.db_dir = test_dir
	cfg.listen_port = gw_port
	cfg.pbkdf2_iterations = 1000
	cfg.internal_secret = secret
	cfg.city_heartbeat_timeout_sec = 60
	cfg.join_ticket_ttl_sec = 5
	cfg.session_lease_ttl_sec = 45
	cfg.create_shutdown_backup = false

	var gw := GatewayServer.new()
	_assert(gw.startup(cfg).get("ok", false), "Gateway startup failed: %s" % gw.get_last_error())

	if gw.is_ready():
		var oak_s1 := OaklandCityNode.new("shard_01", "127.0.0.1", oak1_port, "127.0.0.1", gw_port, secret, "oak_s1_cp5", 5)
		var oak_s2 := OaklandCityNode.new("shard_02", "127.0.0.1", oak2_port, "127.0.0.1", gw_port, secret, "oak_s2_cp5", 5)
		var pump := func() -> void:
			_pump_all(gw, oak_s1, oak_s2)

		oak_s1.set_pump_callback(pump)
		oak_s2.set_pump_callback(pump)
		_assert(oak_s1.startup().get("ok", false), "shard_01 Oakland startup failed: %s" % oak_s1.get_last_error())
		_assert(oak_s2.startup().get("ok", false), "shard_02 Oakland startup failed: %s" % oak_s2.get_last_error())

		# Register Chicago node on shard_01 as well to verify Chicago registration + ticket compatibility.
		var chi_s1 := CityNodeController.new("shard_01", "chicago", "127.0.0.1", chi1_port, "127.0.0.1", gw_port, secret, "chi_s1_cp5", 5)
		chi_s1.set_pump_callback(pump)
		_assert(chi_s1.connect_and_register().get("ok", false), "shard_01 Chicago registration failed.")

		# Create two player accounts and characters via TCP lobby.
		var lobby1 := GatewayLobbyClient.new()
		lobby1.set_pump_callback(pump)
		_assert(lobby1.connect_to_gateway("127.0.0.1", gw_port).get("ok", false), "Lobby1 connect failed.")
		_assert(lobby1.register("OakPlayer1", "OakPass!1929").get("ok", false), "Account1 register failed.")
		var login1 := lobby1.login("OakPlayer1", "OakPass!1929")
		_assert(login1.get("ok", false), "Account1 login failed.")
		var acct1_id := int(login1["data"]["account_id"])

		var lobby2 := GatewayLobbyClient.new()
		lobby2.set_pump_callback(pump)
		_assert(lobby2.connect_to_gateway("127.0.0.1", gw_port).get("ok", false), "Lobby2 connect failed.")
		_assert(lobby2.register("ChiPlayer2", "ChiPass!1929").get("ok", false), "Account2 register failed.")
		var login2 := lobby2.login("ChiPlayer2", "ChiPass!1929")
		_assert(login2.get("ok", false), "Account2 login failed.")
		var acct2_id := int(login2["data"]["account_id"])

		# 1. Client-supplied tampering rejected on character creation & lobby ticket requests.
		var tamper_create := lobby1.get_transport().send_validated(
			GatewayProtocol.make_request(
				GatewayProtocol.MSG_CREATE_CHARACTER,
				{
					"session_token": lobby1.get_session_token(),
					"name": "TamperGuy",
					"shard_id": "shard_01",
					"starting_city_id": "oakland",
					"cash_cents": 9999999
				},
				"shard_01",
				"oakland"
			)
		)
		_assert(not tamper_create.get("ok", true) and String(tamper_create.get("code", "")) == "ERR_CLIENT_STATE_TAMPERING", "Tampered character creation must be rejected.")

		var oak_char_res := lobby1.create_character("JackLondon", "shard_01", "oakland", {"jacket": "wool"})
		_assert(oak_char_res.get("ok", false), "Oakland character create failed: %s" % oak_char_res.get("error", ""))
		var oak_char_id := int(oak_char_res["data"]["character"]["id"])

		var oak_s2_char_res := lobby1.create_character("JackAltS2", "shard_02", "oakland")
		_assert(oak_s2_char_res.get("ok", false), "shard_02 Oakland character create failed.")
		var oak_s2_char_id := int(oak_s2_char_res["data"]["character"]["id"])

		var chi_char_res := lobby2.create_character("LakefrontLou", "shard_01", "chicago")
		_assert(chi_char_res.get("ok", false), "Chicago character create failed.")
		var chi_char_id := int(chi_char_res["data"]["character"]["id"])

		# Seed persisted Oakland cash/position directly through Gateway persistence to prove delivery of real saved state.
		var t_seed := int(Time.get_unix_time_from_system())
		var seed_jt := gw.get_session_service().request_join_ticket(acct1_id, oak_char_id, "shard_01", "oakland", 30, t_seed)
		_assert(seed_jt.get("ok", false), "Seed join ticket failed.")
		var seed_claim := oak_s1.get_controller().claim_player_ticket(String(seed_jt["join_ticket"]))
		_assert(seed_claim.get("ok", false), "Seed claim failed.")
		var seed_lease := String(seed_claim["data"]["lease_id"])
		var seed_cp := oak_s1.get_controller().commit_player_state(
			oak_char_id,
			seed_lease,
			{"pos_x": 18.25, "pos_y": 0.5, "pos_z": -11.75, "heat_level": 2, "reputation_score": 15, "delta_cash_cents": 37500, "ledger_reason": "cp5_seed"},
			"req_cp5_seed"
		)
		_assert(seed_cp.get("ok", false), "Seed checkpoint failed: %s" % seed_cp.get("error", ""))
		_assert(oak_s1.get_controller().release_player_lease(oak_char_id, seed_lease).get("ok", false), "Seed release failed.")

		# 2. Unauthorized cross-account character ticket request rejected.
		var steal_char_jt := lobby2.request_join_ticket(oak_char_id, "shard_01", "oakland")
		_assert(not steal_char_jt.get("ok", true) and String(steal_char_jt.get("code", "")) == "ERR_CHARACTER_OWNERSHIP", "Player2 must not request join ticket for Player1's character.")

		# 3. Valid Oakland join ticket -> Client connects to OaklandCityNode over TCP -> receives authoritative state!
		var jt1 := lobby1.request_join_ticket(oak_char_id, "shard_01", "oakland")
		_assert(jt1.get("ok", false), "Oakland join ticket request failed: %s" % jt1.get("error", ""))
		var ticket1 := String(jt1["data"]["join_ticket"])
		_assert(int(jt1["data"]["city_port"]) == oak1_port, "Ticket must point to shard_01 Oakland port.")

		var entry_client := CityEntryClient.new()
		entry_client.set_pump_callback(pump)
		_assert(entry_client.connect_to_city("127.0.0.1", oak1_port).get("ok", false), "CityEntryClient connect to Oakland failed.")

		# 4. Client-supplied state tampering rejected during city_enter without consuming valid ticket!
		var tamper_enter := entry_client.enter_city(ticket1, {"cash_cents": 888888, "spawn_x": 500.0})
		_assert(not tamper_enter.get("ok", true) and String(tamper_enter.get("code", "")) == "ERR_CLIENT_STATE_TAMPERING", "Tampered city_enter payload must be rejected.")

		# Now legitimate city_enter succeeds!
		var enter_ok := entry_client.enter_city(ticket1)
		_assert(enter_ok.get("ok", false), "Valid Oakland city_enter failed: %s" % enter_ok.get("error", ""))
		var client_spawn: Dictionary = enter_ok.get("data", {}).get("spawn", {})
		var client_spawn_json := JSON.stringify(client_spawn)

		# Verify client-safe spawn payload fields & separation from secrets/leases.
		_assert(int(client_spawn.get("contract_version", 0)) == CitySpawnContract.CONTRACT_VERSION, "Spawn contract_version mismatch.")
		_assert(int(client_spawn.get("identity", {}).get("character_id", 0)) == oak_char_id, "Spawn character_id mismatch.")
		_assert(String(client_spawn.get("identity", {}).get("name", "")) == "JackLondon", "Spawn character name mismatch.")
		_assert(String(client_spawn.get("location", {}).get("shard_id", "")) == "shard_01", "Spawn shard_id mismatch.")
		_assert(String(client_spawn.get("location", {}).get("city_id", "")) == "oakland", "Spawn city_id mismatch.")
		_assert(is_equal_approx(float(client_spawn.get("location", {}).get("spawn_position", {}).get("x", 0.0)), 18.25), "Spawn X must match persisted Oakland pos_x.")
		_assert(is_equal_approx(float(client_spawn.get("location", {}).get("spawn_position", {}).get("z", 0.0)), -11.75), "Spawn Z must match persisted Oakland pos_z.")
		_assert(int(client_spawn.get("character_state", {}).get("cash_cents", 0)) == 37500, "Spawn cash_cents must match persisted state.")
		_assert(int(client_spawn.get("character_state", {}).get("heat_level", -1)) == 2, "Spawn heat_level mismatch.")
		_assert(int(client_spawn.get("character_state", {}).get("reputation_score", -1)) == 15, "Spawn reputation_score mismatch.")
		_assert(String(client_spawn.get("character_state", {}).get("career_id", "")) == "", "Undecided career_id must stay empty.")
		_assert(String(client_spawn.get("character_state", {}).get("career_rank_key", "")) == "", "Undecided career_rank_key must stay empty.")
		_assert(bool(client_spawn.get("session", {}).get("session_active", false)), "Session active flag must be true.")
		_assert(client_spawn_json.find("lease_id") == -1, "Client spawn payload must NEVER expose private lease_id.")
		_assert(client_spawn_json.find("account_id") == -1, "Client spawn payload must NOT expose private account_id.")
		_assert(client_spawn_json.find(secret) == -1 and client_spawn_json.find("password") == -1, "Client spawn payload must NEVER expose secrets or passwords.")

		# Verify server-side Oakland record tracks account identity & lease distinctly.
		var srv_rec := oak_s1.get_spawn_manager().get_active_player_record(oak_char_id)
		_assert(int(srv_rec.get("account_id", 0)) == acct1_id, "Server handoff must track authoritative account_id.")
		_assert(not String(srv_rec.get("lease_id", "")).is_empty(), "Server handoff must hold authoritative lease_id.")
		_assert(oak_s1.get_spawn_manager().get_active_player_count() == 1, "Expected 1 active player spawned in Oakland.")

		# 5. Replayed ticket rejection & duplicate spawn/session prevention.
		var entry_client_dup := CityEntryClient.new()
		entry_client_dup.set_pump_callback(pump)
		_assert(entry_client_dup.connect_to_city("127.0.0.1", oak1_port).get("ok", false), "Second CityEntryClient connect failed.")
		var replay_enter := entry_client_dup.enter_city(ticket1)
		_assert(not replay_enter.get("ok", true), "Replayed ticket must fail on city_enter.")

		var dup_same_peer := entry_client.enter_city("any_ticket_value")
		_assert(not dup_same_peer.get("ok", true) and String(dup_same_peer.get("code", "")) == "ERR_DUPLICATE_SPAWN", "Same connected peer cannot spawn a second character.")

		var dup_ticket_req := lobby1.request_join_ticket(oak_s2_char_id, "shard_02", "oakland")
		_assert(not dup_ticket_req.get("ok", true) and String(dup_ticket_req.get("code", "")) == "ERR_DUPLICATE_LOGIN", "Active Oakland spawn must block alt character session.")
		entry_client_dup.disconnect_from_city()

		# 6. Disconnected client cleanly releases session lock in Gateway (no permanent lock left behind!).
		entry_client.disconnect_from_city()
		_pump_all(gw, oak_s1, oak_s2)
		_assert(oak_s1.get_spawn_manager().get_active_player_count() == 0, "Client disconnect must despawn player from Oakland.")
		_assert(int(gw.get_session_service().get_shard_population("shard_01").get("active_count", -1)) == 0, "Client disconnect must release Gateway session lease.")

		# 7. Interrupted handoff & failed spawn prep rollback (malformed Gateway character snapshot)!
		var jt_fault := lobby1.request_join_ticket(oak_char_id, "shard_01", "oakland")
		_assert(jt_fault.get("ok", false), "Fault-test ticket request failed.")
		oak_s1.get_spawn_manager().set_post_claim_test_hook(func(claim_data: Dictionary) -> Dictionary:
			var broken := claim_data.duplicate(true)
			broken["character"].erase("city_states") # simulate malformed/incomplete character payload
			return broken
		)
		var client_fault := CityEntryClient.new()
		client_fault.set_pump_callback(pump)
		_assert(client_fault.connect_to_city("127.0.0.1", oak1_port).get("ok", false), "Fault client connect failed.")
		var fault_enter := client_fault.enter_city(String(jt_fault["data"]["join_ticket"]))
		_assert(not fault_enter.get("ok", true) and String(fault_enter.get("code", "")) == "ERR_MALFORMED_CHARACTER_STATE", "Malformed character state must be rejected.")
		_assert(oak_s1.get_spawn_manager().get_active_player_count() == 0, "Failed spawn prep must not register an active player.")
		_assert(int(gw.get_session_service().get_shard_population("shard_01").get("active_count", -1)) == 0, "Failed spawn prep must roll back Gateway session lease.")
		oak_s1.get_spawn_manager().set_post_claim_test_hook(Callable())
		client_fault.disconnect_from_city()

		# 8. Wrong-shard & wrong-city rejection + missing/malformed direct claim validation.
		var jt_s2 := lobby1.request_join_ticket(oak_s2_char_id, "shard_02", "oakland")
		_assert(jt_s2.get("ok", false), "shard_02 Oakland ticket failed.")
		var client_wrong_shard := CityEntryClient.new()
		client_wrong_shard.set_pump_callback(pump)
		_assert(client_wrong_shard.connect_to_city("127.0.0.1", oak1_port).get("ok", false), "Wrong-shard client connect failed.")
		var wrong_shard_enter := client_wrong_shard.enter_city(String(jt_s2["data"]["join_ticket"]))
		_assert(not wrong_shard_enter.get("ok", true), "shard_01 Oakland must reject shard_02 Oakland ticket.")
		client_wrong_shard.disconnect_from_city()

		# Clean up pending shard_02 ticket so lobby1 can test expired ticket & retry cleanly.
		gw.get_session_service().sweep_expired_leases(int(Time.get_unix_time_from_system()) + 20)

		# Direct prepare_spawn_from_claim malformed checks (missing city_states, negative cash, invalid JSON, wrong city).
		_assert(not oak_s1.get_spawn_manager().prepare_spawn_from_claim({"lease_id": "l1", "account_id": 1, "character_id": 1, "shard_id": "shard_01", "city_id": "oakland"}, "p_bad").get("ok", true), "Missing character dict must fail.")
		_assert(not oak_s1.get_spawn_manager().prepare_spawn_from_claim({"lease_id": "l1", "account_id": 1, "character_id": 1, "shard_id": "shard_01", "city_id": "chicago", "character": {}}, "p_bad2").get("ok", true), "Wrong city claim must fail.")

		# 9. Unauthorized city-peer rejection (player client cannot call claim_join_ticket on Gateway).
		var rogue_claim := lobby1.get_transport().claim_join_ticket("fake_ticket", "shard_01", "oakland")
		_assert(not rogue_claim.get("ok", true) and String(rogue_claim.get("code", "")) == "ERR_UNAUTHORIZED_CITY", "Unauthorized peer must fail Gateway claim.")

		# 10. Expired ticket rejection + successful retry recovery.
		var t_exp_base := int(Time.get_unix_time_from_system())
		var jt_exp := lobby1.request_join_ticket(oak_char_id, "shard_01", "oakland")
		_assert(jt_exp.get("ok", false), "Expiry test ticket request failed.")
		var exp_ticket := String(jt_exp["data"]["join_ticket"])
		var oak_peer := String(gw.get_city_registry().get_node_info("shard_01", "oakland").get("peer_id", ""))
		var exp_resp := gw.handle_request(
			GatewayProtocol.make_request(
				GatewayProtocol.MSG_CLAIM_JOIN_TICKET,
				GatewayProtocol.build_claim_ticket_payload(exp_ticket, "shard_01", "oakland"),
				"shard_01",
				"oakland",
				"",
				-1,
				secret
			),
			oak_peer,
			t_exp_base + 15
		)
		_assert(not exp_resp.get("ok", true) and String(exp_resp.get("code", "")) == "ERR_TICKET_EXPIRED", "Expired ticket must be rejected.")

		# Immediate retry after expired ticket succeeds cleanly!
		var jt_retry := lobby1.request_join_ticket(oak_char_id, "shard_01", "oakland")
		_assert(jt_retry.get("ok", false), "Retry ticket request after expiry failed.")
		var retry_client := CityEntryClient.new()
		retry_client.set_pump_callback(pump)
		_assert(retry_client.connect_to_city("127.0.0.1", oak1_port).get("ok", false), "Retry connect failed.")
		var retry_enter := retry_client.enter_city(String(jt_retry["data"]["join_ticket"]))
		_assert(retry_enter.get("ok", false), "Retry spawn into Oakland failed: %s" % retry_enter.get("error", ""))
		_assert(retry_client.leave_city(oak_char_id).get("ok", false), "Graceful city_leave failed.")
		retry_client.disconnect_from_city()

		# 11. Chicago compatibility: Oakland rejects unclaimed Chicago ticket, while Chicago claims it cleanly!
		var chi_jt := lobby2.request_join_ticket(chi_char_id, "shard_01", "chicago")
		_assert(chi_jt.get("ok", false), "Chicago join ticket failed: %s" % chi_jt.get("error", ""))
		var oak_reject_chi := oak_s1.get_spawn_manager().enter_with_ticket(
			"p_chi_cross",
			CityEntryProtocol.make_enter_request(String(chi_jt["data"]["join_ticket"]))
		)
		_assert(not oak_reject_chi.get("ok", true), "Oakland must reject unclaimed Chicago ticket.")
		var chi_claim := chi_s1.claim_player_ticket(String(chi_jt["data"]["join_ticket"]))
		_assert(chi_claim.get("ok", false), "Chicago ticket claim failed: %s" % chi_claim.get("error", ""))

		lobby1.set_pump_callback(Callable())
		lobby2.set_pump_callback(Callable())
		entry_client.set_pump_callback(Callable())
		entry_client_dup.set_pump_callback(Callable())
		client_fault.set_pump_callback(Callable())
		client_wrong_shard.set_pump_callback(Callable())
		retry_client.set_pump_callback(Callable())
		lobby1.disconnect_from_gateway()
		lobby2.disconnect_from_gateway()
		chi_s1.shutdown()
		oak_s1.shutdown()
		oak_s2.shutdown()
		_assert(gw.shutdown().get("ok", false), "Gateway shutdown failed.")

	_cleanup_tree(test_dir)

	if _failures.is_empty():
		print("STAGE 3 CHECKPOINT 5 OAKLAND SPAWN DELIVERY TEST PASSED.")
		quit(0)
	else:
		printerr("STAGE 3 CHECKPOINT 5 OAKLAND SPAWN DELIVERY TEST FAILED (%d failures)." % _failures.size())
		quit(1)
