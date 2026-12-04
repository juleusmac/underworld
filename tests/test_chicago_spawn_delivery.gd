extends SceneTree
## Automated verification suite for Stage 3 Checkpoint 6: Chicago handshake compatibility & dual-city shard coexistence.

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


func _pick_free_port(start_port: int = 17900) -> int:
	for port: int in range(start_port, start_port + 150):
		var probe := TCPServer.new()
		if probe.listen(port, "127.0.0.1") == OK:
			probe.stop()
			return port
	return start_port


func _pump_nodes(gw: GatewayServer, nodes: Array[CitySimulationNode]) -> void:
	if gw != null and gw.is_ready():
		gw.poll_network()
	for node: CitySimulationNode in nodes:
		if node != null and node.is_running():
			node.get_spawn_manager().poll_clients()


func _run() -> void:
	print("=== Stage 3 Checkpoint 6: Chicago Handshake Compatibility & Multi-City Test ===")
	var test_dir := OS.get_user_data_dir().path_join("test_stage3_cp6_chicago_spawn_%d" % int(Time.get_unix_time_from_system()))
	_cleanup_tree(test_dir)

	var gw_port := _pick_free_port(17900)
	var oak1_port := _pick_free_port(17940)
	var chi1_port := _pick_free_port(17960)
	var chi2_port := _pick_free_port(17980)
	var secret := "chicago_compat_cp6_secret_1929"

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
		# 1. Reject invalid shard/city configuration cleanly without leaving listener open.
		var bad_chi := ChicagoCityNode.new("chicago_only", "127.0.0.1", _pick_free_port(18000), "127.0.0.1", gw_port, secret, "bad_chi")
		var bad_start := bad_chi.startup()
		_assert(not bad_start.get("ok", true) and String(bad_start.get("code", "")) == "ERR_INVALID_SHARD", "Chicago node must reject invalid shard_id.")
		_assert(not bad_chi.is_running(), "Invalid Chicago node must not run.")

		var bad_city := CitySimulationNode.new("detroit", "shard_01", "127.0.0.1", _pick_free_port(18010), "127.0.0.1", gw_port, secret, "bad_city")
		_assert(not bad_city.startup().get("ok", true), "CitySimulationNode must reject unsupported city_id.")

		# 2. Start Oakland + Chicago on shard_01 AND Chicago on shard_02 simultaneously.
		var oak_s1 := OaklandCityNode.new("shard_01", "127.0.0.1", oak1_port, "127.0.0.1", gw_port, secret, "oak_s1_cp6", 5)
		var chi_s1 := ChicagoCityNode.new("shard_01", "127.0.0.1", chi1_port, "127.0.0.1", gw_port, secret, "chi_s1_cp6", 5)
		var chi_s2 := ChicagoCityNode.new("shard_02", "127.0.0.1", chi2_port, "127.0.0.1", gw_port, secret, "chi_s2_cp6", 5)

		var active_gw := {"gw": gw}
		var node_list: Array[CitySimulationNode] = [oak_s1, chi_s1, chi_s2]
		var pump := func() -> void:
			_pump_nodes(active_gw["gw"] as GatewayServer, node_list)

		for n: CitySimulationNode in node_list:
			n.set_pump_callback(pump)
			var sres := n.startup()
			_assert(sres.get("ok", false), "%s/%s startup failed: %s" % [n.get_shard_id(), n.get_city_id(), n.get_last_error()])
			_assert(n.is_running(), "%s/%s must be running." % [n.get_shard_id(), n.get_city_id()])

		# Confirm both Oakland and Chicago are ONLINE within shard_01, and shard cap = 100.
		var shards_check := gw.handle_request(GatewayProtocol.make_request(GatewayProtocol.MSG_LIST_SHARDS))
		_assert(shards_check.get("ok", false), "list_shards failed.")
		var shard_01: Dictionary = shards_check["data"]["shards"][0]
		_assert(String(shard_01["shard_id"]) == "shard_01", "Expected shard_01 first.")
		_assert(int(shard_01["player_cap"]) == 100, "Official shard cap must be 100 (not 100 per city).")
		_assert(int(shard_01["online_cities"]) == 2, "shard_01 must report both Oakland and Chicago online.")
		_assert(bool(shard_01["cities"]["oakland"]["available"]) and bool(shard_01["cities"]["chicago"]["available"]), "Both cities must be available in shard_01.")

		# 3. Register accounts & create characters in Chicago (shard_01, shard_02) and Oakland (shard_01).
		var lobby1 := GatewayLobbyClient.new()
		var lobby2 := GatewayLobbyClient.new()
		var lobby3 := GatewayLobbyClient.new()
		for l: GatewayLobbyClient in [lobby1, lobby2, lobby3]:
			l.set_pump_callback(pump)
			_assert(l.connect_to_gateway("127.0.0.1", gw_port).get("ok", false), "Lobby connect failed.")

		_assert(lobby1.register("ChiUser1", "ChiPass!1929").get("ok", false), "Register 1 failed.")
		_assert(lobby2.register("OakUser2", "OakPass!1929").get("ok", false), "Register 2 failed.")
		_assert(lobby3.register("CapUser3", "CapPass!1929").get("ok", false), "Register 3 failed.")
		var l1 := lobby1.login("ChiUser1", "ChiPass!1929")
		var l2 := lobby2.login("OakUser2", "OakPass!1929")
		var l3 := lobby3.login("CapUser3", "CapPass!1929")
		_assert(l1.get("ok", false) and l2.get("ok", false) and l3.get("ok", false), "Logins failed.")
		var acct1_id := int(l1["data"]["account_id"])

		var chi_char1_id := int(lobby1.create_character("Loop_Louie", "shard_01", "chicago", {"hat": "bowler"})["data"]["character"]["id"])
		var oak_alt1_id := int(lobby1.create_character("Bay_Louie", "shard_01", "oakland")["data"]["character"]["id"])
		var chi_s2_id := int(lobby1.create_character("Lake_Louie", "shard_02", "chicago")["data"]["character"]["id"])
		var oak_char2_id := int(lobby2.create_character("Fruitvale_Sal", "shard_01", "oakland")["data"]["character"]["id"])
		var chi_char3_id := int(lobby3.create_character("Maxwell_Max", "shard_01", "chicago")["data"]["character"]["id"])

		# Seed persisted Chicago state via Gateway to confirm authoritative state delivery.
		var t_seed := int(Time.get_unix_time_from_system())
		var seed_jt := gw.get_session_service().request_join_ticket(acct1_id, chi_char1_id, "shard_01", "chicago", 30, t_seed)
		_assert(seed_jt.get("ok", false), "Seed Chicago ticket failed.")
		var seed_claim := chi_s1.get_controller().claim_player_ticket(String(seed_jt["join_ticket"]))
		_assert(seed_claim.get("ok", false), "Seed Chicago claim failed.")
		var seed_lease := String(seed_claim["data"]["lease_id"])
		var seed_cp := chi_s1.get_controller().commit_player_state(
			chi_char1_id,
			seed_lease,
			{"pos_x": -14.5, "pos_y": 0.5, "pos_z": 27.25, "heat_level": 4, "reputation_score": 22, "delta_cash_cents": 61200, "ledger_reason": "cp6_seed"},
			"req_cp6_chi_seed"
		)
		_assert(seed_cp.get("ok", false), "Seed Chicago checkpoint failed.")
		_assert(chi_s1.get_controller().release_player_lease(chi_char1_id, seed_lease).get("ok", false), "Seed lease release failed.")

		# 4. Valid Chicago join ticket & authoritative character-state delivery over TCP.
		var chi_jt := lobby1.request_join_ticket(chi_char1_id, "shard_01", "chicago")
		_assert(chi_jt.get("ok", false), "Chicago join ticket failed: %s" % chi_jt.get("error", ""))
		var chi_ticket := String(chi_jt["data"]["join_ticket"])
		_assert(int(chi_jt["data"]["city_port"]) == chi1_port, "Ticket must return Chicago port.")
		_assert(not chi_jt["data"].has("lease_id"), "Player ticket response must not expose lease_id.")

		var chi_client := CityEntryClient.new()
		chi_client.set_pump_callback(pump)
		_assert(chi_client.connect_to_city("127.0.0.1", chi1_port).get("ok", false), "CityEntryClient connect to Chicago failed.")

		# Reject client-supplied character state tampering on Chicago entry without burning ticket.
		var tamper_chi := chi_client.enter_city(chi_ticket, {"cash_cents": 999999, "spawn_z": 999.0})
		_assert(not tamper_chi.get("ok", true) and String(tamper_chi.get("code", "")) == "ERR_CLIENT_STATE_TAMPERING", "Chicago must reject client state tampering.")

		var chi_enter := chi_client.enter_city(chi_ticket)
		_assert(chi_enter.get("ok", false), "Chicago city_enter failed: %s" % chi_enter.get("error", ""))
		var chi_spawn: Dictionary = chi_enter["data"]["spawn"]
		var chi_spawn_json := JSON.stringify(chi_spawn)
		_assert(int(chi_spawn["contract_version"]) == CitySpawnContract.CONTRACT_VERSION, "Chicago spawn contract_version mismatch.")
		_assert(int(chi_spawn["identity"]["character_id"]) == chi_char1_id, "Chicago character_id mismatch.")
		_assert(String(chi_spawn["identity"]["name"]) == "Loop_Louie", "Chicago character name mismatch.")
		_assert(String(chi_spawn["location"]["shard_id"]) == "shard_01", "Chicago shard_id mismatch.")
		_assert(String(chi_spawn["location"]["city_id"]) == "chicago", "Chicago city_id mismatch.")
		_assert(is_equal_approx(float(chi_spawn["location"]["spawn_position"]["x"]), -14.5), "Chicago spawn X mismatch.")
		_assert(is_equal_approx(float(chi_spawn["location"]["spawn_position"]["z"]), 27.25), "Chicago spawn Z mismatch.")
		_assert(int(chi_spawn["character_state"]["cash_cents"]) == 61200, "Chicago cash_cents mismatch.")
		_assert(int(chi_spawn["character_state"]["heat_level"]) == 4, "Chicago heat_level mismatch.")
		_assert(int(chi_spawn["character_state"]["reputation_score"]) == 22, "Chicago reputation_score mismatch.")
		_assert(String(chi_spawn["character_state"]["career_id"]) == "" and String(chi_spawn["character_state"]["career_rank_key"]) == "", "Undecided career fields must stay empty.")
		_assert(chi_spawn_json.find("lease_id") == -1 and chi_spawn_json.find("account_id") == -1 and chi_spawn_json.find(secret) == -1, "Chicago spawn must not expose private IDs or secrets.")

		# 5. Replay rejection on already-claimed Chicago ticket.
		var chi_replay_client := CityEntryClient.new()
		chi_replay_client.set_pump_callback(pump)
		_assert(chi_replay_client.connect_to_city("127.0.0.1", chi1_port).get("ok", false), "Replay client connect failed.")
		_assert(not chi_replay_client.enter_city(chi_ticket).get("ok", true), "Chicago must reject replayed ticket.")
		chi_replay_client.disconnect_from_city()

		# 6. Duplicate session prevented across Chicago and Oakland!
		var dup_oak_alt := lobby1.request_join_ticket(oak_alt1_id, "shard_01", "oakland")
		_assert(not dup_oak_alt.get("ok", true) and String(dup_oak_alt.get("code", "")) == "ERR_DUPLICATE_LOGIN", "Active Chicago session must block Oakland alt login.")

		# 7. Simultaneous Oakland & Chicago players in shard_01 + shared shard population tracking.
		var oak_jt := lobby2.request_join_ticket(oak_char2_id, "shard_01", "oakland")
		_assert(oak_jt.get("ok", false), "Oakland join ticket in shard_01 failed.")
		var oak_client := CityEntryClient.new()
		oak_client.set_pump_callback(pump)
		_assert(oak_client.connect_to_city("127.0.0.1", oak1_port).get("ok", false), "Oakland client connect failed.")
		var oak_enter := oak_client.enter_city(String(oak_jt["data"]["join_ticket"]))
		_assert(oak_enter.get("ok", false), "Oakland enter failed while Chicago active.")
		_assert(chi_s1.get_spawn_manager().get_active_player_count() == 1 and oak_s1.get_spawn_manager().get_active_player_count() == 1, "Both cities in shard_01 must hold 1 player each.")

		# Enforce shared 100-per-shard cap (test simulated cap=2 across Oakland + Chicago combined -> 3rd login in Chicago rejected!).
		var cap_res := gw.get_session_service().request_join_ticket(
			int(l3["data"]["account_id"]), chi_char3_id, "shard_01", "chicago", 30, -1, 2
		)
		_assert(not cap_res.get("ok", true) and String(cap_res.get("code", "")) == "ERR_SHARD_FULL", "Official shard cap must count Oakland + Chicago players together.")

		# 8. Chicago rejects Oakland-destination tickets & wrong-shard tickets.
		var oak_char3_id := int(lobby3.create_character("Oak_Third", "shard_01", "oakland")["data"]["character"]["id"])
		var oak_only_jt := lobby3.request_join_ticket(oak_char3_id, "shard_01", "oakland")
		_assert(oak_only_jt.get("ok", false), "Oakland ticket for lobby3 failed.")
		var chi_reject_oak := chi_s1.get_spawn_manager().enter_with_ticket(
			"p_oak_to_chi",
			CityEntryProtocol.make_enter_request(String(oak_only_jt["data"]["join_ticket"]))
		)
		_assert(not chi_reject_oak.get("ok", true), "Chicago must reject Oakland-destination ticket.")
		gw.get_session_service().sweep_expired_leases(int(Time.get_unix_time_from_system()) + 10)

		# Wrong-shard check: shard_02/chicago ticket rejected by shard_01/chicago.
		_assert(chi_client.leave_city(chi_char1_id).get("ok", false), "Chicago leave failed.")
		chi_client.disconnect_from_city()

		var s2_chi_jt := lobby1.request_join_ticket(chi_s2_id, "shard_02", "chicago")
		_assert(s2_chi_jt.get("ok", false), "shard_02 Chicago ticket failed.")
		var wrong_shard_client := CityEntryClient.new()
		wrong_shard_client.set_pump_callback(pump)
		_assert(wrong_shard_client.connect_to_city("127.0.0.1", chi1_port).get("ok", false), "Wrong-shard client connect failed.")
		_assert(not wrong_shard_client.enter_city(String(s2_chi_jt["data"]["join_ticket"])).get("ok", true), "shard_01 Chicago must reject shard_02 Chicago ticket.")
		wrong_shard_client.disconnect_from_city()
		gw.get_session_service().sweep_expired_leases(int(Time.get_unix_time_from_system()) + 10)

		# 9. Chicago rejects unauthorized city peer & expired tickets.
		var unauth_claim := lobby1.get_transport().claim_join_ticket("any", "shard_01", "chicago")
		_assert(not unauth_claim.get("ok", true) and String(unauth_claim.get("code", "")) == "ERR_UNAUTHORIZED_CITY", "Unauthorized peer must fail Chicago claim.")

		var t_exp := int(Time.get_unix_time_from_system())
		var exp_jt := lobby1.request_join_ticket(chi_char1_id, "shard_01", "chicago")
		_assert(exp_jt.get("ok", false), "Expired-test ticket failed.")
		var chi_peer := String(gw.get_city_registry().get_node_info("shard_01", "chicago").get("peer_id", ""))
		var exp_resp := gw.handle_request(
			GatewayProtocol.make_request(
				GatewayProtocol.MSG_CLAIM_JOIN_TICKET,
				GatewayProtocol.build_claim_ticket_payload(String(exp_jt["data"]["join_ticket"]), "shard_01", "chicago"),
				"shard_01",
				"chicago",
				"",
				-1,
				secret
			),
			chi_peer,
			t_exp + 15
		)
		_assert(not exp_resp.get("ok", true) and String(exp_resp.get("code", "")) == "ERR_TICKET_EXPIRED", "Chicago claim must reject expired ticket.")

		# 10. One city's disconnect does NOT unregister or corrupt the other city in shard_01.
		chi_s1.get_controller().simulate_unexpected_disconnect()
		gw.poll_network()
		_assert(not gw.get_city_registry().is_city_available("shard_01", "chicago"), "Disconnected Chicago must be unavailable.")
		_assert(gw.get_city_registry().is_city_available("shard_01", "oakland"), "Oakland must stay ONLINE when Chicago disconnects.")
		_assert(oak_s1.is_running() and oak_s1.get_spawn_manager().get_active_player_count() == 1, "Oakland active player must stay intact when Chicago disconnects.")

		# Reconnect Chicago cleanly, then disconnect Oakland and verify Chicago stays ONLINE!
		_assert(chi_s1.reconnect().get("ok", false), "Chicago reconnect failed: %s" % chi_s1.get_last_error())
		_assert(gw.get_city_registry().is_city_available("shard_01", "chicago"), "Chicago must be ONLINE again after reconnect.")

		oak_s1.get_controller().simulate_unexpected_disconnect()
		gw.poll_network()
		_assert(not gw.get_city_registry().is_city_available("shard_01", "oakland"), "Disconnected Oakland must be unavailable.")
		_assert(gw.get_city_registry().is_city_available("shard_01", "chicago"), "Chicago must stay ONLINE when Oakland disconnects.")
		_assert(oak_s1.reconnect().get("ok", false), "Oakland reconnect failed.")

		# Cleanly leave Oakland player before restart check.
		_assert(oak_client.leave_city(oak_char2_id).get("ok", false), "Oakland leave failed.")
		oak_client.disconnect_from_city()

		# 11. Gateway restart & city re-registration preserves SQLite state and resumes Chicago entry.
		lobby1.disconnect_from_gateway()
		lobby2.disconnect_from_gateway()
		lobby3.disconnect_from_gateway()
		_assert(gw.shutdown().get("ok", false), "Gateway shutdown failed.")

		var gw2 := GatewayServer.new()
		var gw2_port := _pick_free_port(18100)
		cfg.listen_port = gw2_port
		_assert(gw2.startup(cfg).get("ok", false), "Gateway restart failed: %s" % gw2.get_last_error())
		active_gw["gw"] = gw2

		for n: CitySimulationNode in node_list:
			_assert(n.reconnect(gw2_port).get("ok", false), "City %s/%s failed reconnect after Gateway restart: %s" % [n.get_shard_id(), n.get_city_id(), n.get_last_error()])

		_assert(gw2.get_city_registry().get_online_city_count() == 3, "Expected all 3 cities re-registered on restarted Gateway.")

		var lobby1_r := GatewayLobbyClient.new()
		lobby1_r.set_pump_callback(pump)
		_assert(lobby1_r.connect_to_gateway("127.0.0.1", gw2_port).get("ok", false), "Post-restart lobby connect failed.")
		_assert(lobby1_r.login("ChiUser1", "ChiPass!1929").get("ok", false), "Post-restart login failed.")
		var jt_r := lobby1_r.request_join_ticket(chi_char1_id, "shard_01", "chicago")
		_assert(jt_r.get("ok", false), "Post-restart Chicago join ticket failed: %s" % jt_r.get("error", ""))

		var chi_client_r := CityEntryClient.new()
		chi_client_r.set_pump_callback(pump)
		_assert(chi_client_r.connect_to_city("127.0.0.1", chi1_port).get("ok", false), "Post-restart Chicago city connect failed.")
		var enter_r := chi_client_r.enter_city(String(jt_r["data"]["join_ticket"]))
		_assert(enter_r.get("ok", false), "Post-restart Chicago entry failed: %s" % enter_r.get("error", ""))
		_assert(int(enter_r["data"]["spawn"]["character_state"]["cash_cents"]) == 61200, "Persisted Chicago cash must survive Gateway restart.")
		_assert(chi_client_r.leave_city(chi_char1_id).get("ok", false), "Post-restart leave failed.")

		# Clean up callbacks & shutdown.
		lobby1.set_pump_callback(Callable())
		lobby2.set_pump_callback(Callable())
		lobby3.set_pump_callback(Callable())
		lobby1_r.set_pump_callback(Callable())
		chi_client.set_pump_callback(Callable())
		chi_replay_client.set_pump_callback(Callable())
		oak_client.set_pump_callback(Callable())
		wrong_shard_client.set_pump_callback(Callable())
		chi_client_r.set_pump_callback(Callable())

		chi_client_r.disconnect_from_city()
		lobby1_r.disconnect_from_gateway()
		for n: CitySimulationNode in node_list:
			n.shutdown()
		active_gw["gw"] = null
		_assert(gw2.shutdown().get("ok", false), "Second Gateway shutdown failed.")

	_cleanup_tree(test_dir)

	if _failures.is_empty():
		print("STAGE 3 CHECKPOINT 6 CHICAGO SPAWN COMPATIBILITY TEST PASSED.")
		quit(0)
	else:
		printerr("STAGE 3 CHECKPOINT 6 CHICAGO SPAWN COMPATIBILITY TEST FAILED (%d failures)." % _failures.size())
		quit(1)
