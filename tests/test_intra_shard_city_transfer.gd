extends SceneTree
## Automated verification suite for Stage 3 Checkpoint 7:
## Intra-Shard Oakland <-> Chicago Transfer Handshake, Atomicity, Security & Failure Recovery.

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


func _pick_free_port(start_port: int = 18200) -> int:
	for port: int in range(start_port, start_port + 200):
		var probe := TCPServer.new()
		if probe.listen(port, "127.0.0.1") == OK:
			probe.stop()
			return port
	return start_port


func _pump_nodes(gw: GatewayServer, nodes: Array[CitySimulationNode]) -> void:
	if gw != null and gw.is_ready():
		gw.poll_network()
	for node: CitySimulationNode in nodes:
		if node != null and node.get_spawn_manager().is_listening():
			node.get_spawn_manager().poll_clients()


func _spawn_via_lobby(
	lobby: GatewayLobbyClient,
	entry_client: CityEntryClient,
	char_id: int,
	shard_id: String,
	city_id: String
) -> Dictionary:
	var jt := lobby.request_join_ticket(char_id, shard_id, city_id)
	if not jt.get("ok", false):
		return jt
	var d: Dictionary = jt["data"]
	var conn := entry_client.connect_to_city(String(d["city_host"]), int(d["city_port"]))
	if not conn.get("ok", false):
		return conn
	return entry_client.enter_city(String(d["join_ticket"]))


func _restart_city(node: CitySimulationNode, pump: Callable) -> Dictionary:
	node.set_pump_callback(pump)
	return node.startup()


func _run() -> void:
	print("=== Stage 3 Checkpoint 7: Intra-Shard Oakland <-> Chicago Transfer Test ===")
	var test_dir := OS.get_user_data_dir().path_join("test_stage3_cp7_transfer_%d" % int(Time.get_unix_time_from_system()))
	_cleanup_tree(test_dir)

	var gw_port := _pick_free_port(18200)
	var oak1_port := _pick_free_port(18240)
	var chi1_port := _pick_free_port(18260)
	var oak2_port := _pick_free_port(18280)
	var chi2_port := _pick_free_port(18300)
	var secret := "intra_shard_xfer_cp7_secret_1929"

	var cfg := GatewayConfig.new()
	cfg.db_dir = test_dir
	cfg.listen_port = gw_port
	cfg.pbkdf2_iterations = 1000
	cfg.internal_secret = secret
	cfg.city_heartbeat_timeout_sec = 60
	cfg.join_ticket_ttl_sec = 8
	cfg.session_lease_ttl_sec = 45
	cfg.create_shutdown_backup = false

	var gw := GatewayServer.new()
	_assert(gw.startup(cfg).get("ok", false), "Gateway startup failed: %s" % gw.get_last_error())

	if gw.is_ready():
		var oak_s1 := OaklandCityNode.new("shard_01", "127.0.0.1", oak1_port, "127.0.0.1", gw_port, secret, "oak_s1_cp7", 5)
		var chi_s1 := ChicagoCityNode.new("shard_01", "127.0.0.1", chi1_port, "127.0.0.1", gw_port, secret, "chi_s1_cp7", 5)
		var oak_s2 := OaklandCityNode.new("shard_02", "127.0.0.1", oak2_port, "127.0.0.1", gw_port, secret, "oak_s2_cp7", 5)
		var chi_s2 := ChicagoCityNode.new("shard_02", "127.0.0.1", chi2_port, "127.0.0.1", gw_port, secret, "chi_s2_cp7", 5)

		var active_gw := {"gw": gw}
		var node_list: Array[CitySimulationNode] = [oak_s1, chi_s1, oak_s2, chi_s2]
		var pump := func() -> void:
			_pump_nodes(active_gw["gw"] as GatewayServer, node_list)

		for n: CitySimulationNode in node_list:
			n.set_pump_callback(pump)
			_assert(n.startup().get("ok", false), "%s/%s startup failed: %s" % [n.get_shard_id(), n.get_city_id(), n.get_last_error()])

		# Register accounts & create characters on shard_01 and shard_02.
		var lobby1 := GatewayLobbyClient.new()
		var lobby2 := GatewayLobbyClient.new()
		lobby1.set_pump_callback(pump)
		lobby2.set_pump_callback(pump)
		_assert(lobby1.connect_to_gateway("127.0.0.1", gw_port).get("ok", false), "Lobby 1 connect failed.")
		_assert(lobby2.connect_to_gateway("127.0.0.1", gw_port).get("ok", false), "Lobby 2 connect failed.")
		_assert(lobby1.register("XferUser1", "PassXfer!1929").get("ok", false), "Register 1 failed.")
		_assert(lobby2.register("XferUser2", "PassXfer!1929").get("ok", false), "Register 2 failed.")
		var l1 := lobby1.login("XferUser1", "PassXfer!1929")
		var l2 := lobby2.login("XferUser2", "PassXfer!1929")
		_assert(l1.get("ok", false) and l2.get("ok", false), "Logins failed.")
		var acct1_id := int(l1["data"]["account_id"])
		var acct2_id := int(l2["data"]["account_id"])

		var c1_res := lobby1.create_character("Calumet_Cal", "shard_01", "oakland", {"coat": "wool", "hat": "fedora"})
		var c1_alt_res := lobby1.create_character("Lake_Alt", "shard_02", "chicago")
		var c2_res := lobby2.create_character("Bystander_Ben", "shard_01", "oakland")
		_assert(c1_res.get("ok", false) and c1_alt_res.get("ok", false) and c2_res.get("ok", false), "Character creation failed.")
		var char1_id := int(c1_res["data"]["character"]["id"])
		var char1_alt_id := int(c1_alt_res["data"]["character"]["id"])
		var char2_id := int(c2_res["data"]["character"]["id"])

		# Seed initial persisted data (including pre-seeded Chicago heat/reputation/pos/city_data + career/influence metadata via Gateway SQLite)
		# to confirm full multi-field preservation across bidirectional transfers.
		var seed_wr := gw._persistence.execute_write("seed_cp7_fields", func(store: SQLiteGatewayStore) -> Dictionary:
			var ts_seed := int(Time.get_unix_time_from_system()) - 30
			if not store.execute(
				"UPDATE characters SET career_id = ?, career_rank_key = ?, influence_state_json = ?, cash_cents = ?, bank_cents = ? WHERE id = ?;",
				["syndicate_test_key", "rank_key_1", "{\"oakland_district\":3,\"chicago_ward\":2}", 40000, 150000, char1_id]
			):
				return {"ok": false, "error": store.get_last_error()}
			if not store.execute(
				"""UPDATE character_city_states
				SET heat_level = ?, reputation_score = ?, pos_x = ?, pos_y = ?, pos_z = ?, city_data_json = ?, updated_at = ?
				WHERE character_id = ? AND city_id = 'chicago';""",
				[5, 42, -22.5, 0.5, 19.75, "{\"chi_stash\":\"union_station\"}", ts_seed, char1_id]
			):
				return {"ok": false, "error": store.get_last_error()}
			if not store.execute(
				"""UPDATE character_city_states
				SET heat_level = ?, reputation_score = ?, pos_x = ?, pos_y = ?, pos_z = ?, city_data_json = ?, updated_at = ?
				WHERE character_id = ? AND city_id = 'oakland';""",
				[2, 18, 11.25, 0.5, -8.5, "{\"oak_dock\":\"pier_7\"}", ts_seed, char1_id]
			):
				return {"ok": false, "error": store.get_last_error()}
			return {"ok": true}
		)
		_assert(seed_wr.get("ok", false), "Seed character state failed.")

		# Spawn char1 into Oakland (shard_01) and char2 into Oakland (shard_01) for peer/competing session tests.
		var oak_client1 := CityEntryClient.new()
		var oak_client2 := CityEntryClient.new()
		var chi_client1 := CityEntryClient.new()
		var chi_wrong_shard_client := CityEntryClient.new()
		var oak_return_client := CityEntryClient.new()
		var recover_client := CityEntryClient.new()
		var oak_client_restart := CityEntryClient.new()
		var chi_client_restart := CityEntryClient.new()
		var oak_client_src_drop := CityEntryClient.new()
		var chi_client_src_drop := CityEntryClient.new()
		var oak_client_fail_spawn := CityEntryClient.new()
		var chi_client_fail_spawn := CityEntryClient.new()
		var recover_lobby_entry := CityEntryClient.new()

		for cl: CityEntryClient in [
			oak_client1, oak_client2, chi_client1, chi_wrong_shard_client, oak_return_client,
			recover_client, oak_client_restart, chi_client_restart, oak_client_src_drop,
			chi_client_src_drop, oak_client_fail_spawn, chi_client_fail_spawn, recover_lobby_entry
		]:
			cl.set_pump_callback(pump)

		var s1 := _spawn_via_lobby(lobby1, oak_client1, char1_id, "shard_01", "oakland")
		var s2 := _spawn_via_lobby(lobby2, oak_client2, char2_id, "shard_01", "oakland")
		_assert(s1.get("ok", false), "Initial Oakland spawn failed: %s" % s1.get("error", ""))
		_assert(s2.get("ok", false), "Bystander Oakland spawn failed: %s" % s2.get("error", ""))
		_assert(oak_s1.get_spawn_manager().has_active_player(char1_id), "char1 must be active in Oakland.")
		_assert(not chi_s1.get_spawn_manager().has_active_player(char1_id), "char1 must not be in Chicago yet.")

		# Stage authoritative source-side position & progress updates on Oakland before transfer.
		_assert(oak_s1.get_spawn_manager().stage_authoritative_state_patch(char1_id, {
			"pos_x": 64.5,
			"pos_y": 0.5,
			"pos_z": -31.25,
			"heat_level": 6,
			"reputation_score": 29,
			"delta_cash_cents": 8500,
			"delta_bank_cents": -10000,
			"ledger_reason": "oakland_pre_transfer_sync",
			"city_data": {"oak_dock": "pier_9"}
		}).get("ok", false), "Failed staging Oakland authoritative patch.")

		# 1. Security checks BEFORE valid transfer begins:
		# Client-supplied state tampering & cross-shard override rejected without transferring or burning lease.
		var tamper_xfer := oak_client1.transfer_city(char1_id, "chicago", {"cash_cents": 999999, "to_shard_id": "shard_02"})
		_assert(not tamper_xfer.get("ok", true) and String(tamper_xfer.get("code", "")) == "ERR_CLIENT_STATE_TAMPERING", "Transfer must reject client state/shard tampering.")
		_assert(oak_s1.get_spawn_manager().has_active_player(char1_id), "Tamper rejection must preserve active Oakland session.")

		# Wrong destination: same-city oakland->oakland and unsupported city detroit rejected.
		var same_city_xfer := oak_client1.transfer_city(char1_id, "oakland")
		_assert(not same_city_xfer.get("ok", true) and String(same_city_xfer.get("code", "")) == "ERR_SAME_CITY", "Same-city transfer must fail.")
		var bad_city_xfer := oak_client1.transfer_city(char1_id, "detroit")
		_assert(not bad_city_xfer.get("ok", true) and String(bad_city_xfer.get("code", "")) == "ERR_INVALID_CITY", "Invalid destination city must fail.")

		# Wrong peer/impersonation: oak_client2 (owns char2_id) trying to transfer char1_id rejected.
		var imp_xfer := oak_client2.transfer_city(char1_id, "chicago")
		_assert(not imp_xfer.get("ok", true) and String(imp_xfer.get("code", "")) == "ERR_UNAUTHORIZED_TRANSFER", "Peer cannot transfer another player's character.")

		# Source disconnect BEFORE transfer begins -> TCP transfer rejected safely without mutating DB; reconnect restores continuity.
		oak_s1.get_controller().simulate_unexpected_disconnect()
		_pump_nodes(gw, node_list)
		var src_offline_xfer := oak_client1.transfer_city(char1_id, "chicago")
		_assert(not src_offline_xfer.get("ok", true) and String(src_offline_xfer.get("code", "")) == "ERR_CITY_NOT_READY", "Disconnected source city must reject transfer safely.")
		_assert(oak_s1.reconnect().get("ok", false), "Source Oakland reconnect before transfer failed.")

		# Offline destination rejected cleanly without losing source session or wallet!
		chi_s1.shutdown()
		_assert(not gw.get_city_registry().is_city_available("shard_01", "chicago"), "Chicago should now be offline.")
		var offline_xfer := oak_client1.transfer_city(char1_id, "chicago")
		_assert(not offline_xfer.get("ok", true) and String(offline_xfer.get("code", "")) == "ERR_CITY_UNAVAILABLE", "Transfer to offline Chicago must fail.")
		_assert(oak_s1.get_spawn_manager().has_active_player(char1_id), "Failed offline transfer must leave char1 active in Oakland.")
		_assert(_restart_city(chi_s1, pump).get("ok", false), "Chicago restart failed.")

		# Failed character-state checkpoint (negative wallet delta) rolls back atomically -> active Oakland session preserved!
		var cur_lease := String(oak_s1.get_spawn_manager().get_active_player_record(char1_id)["lease_id"])
		var bad_cp_gw := oak_s1.get_controller().begin_player_transfer(
			char1_id, cur_lease, "chicago", {"delta_cash_cents": -9999999}, "req_bad_cp_cp7"
		)
		_assert(not bad_cp_gw.get("ok", true) and String(bad_cp_gw.get("code", "")) == "ERR_INSUFFICIENT_CASH", "Negative wallet delta must roll back transfer.")
		_assert(oak_s1.get_spawn_manager().has_active_player(char1_id), "Failed checkpoint must not break active Oakland session.")

		# Unauthorized peer & wrong secret calling MSG_BEGIN_CITY_TRANSFER rejected by Gateway.
		var unauth_begin := lobby1.get_transport().begin_city_transfer("shard_01", char1_id, cur_lease, "oakland", "chicago")
		_assert(not unauth_begin.get("ok", true) and String(unauth_begin.get("code", "")) == "ERR_UNAUTHORIZED_CITY", "Client peer without internal secret must fail MSG_BEGIN_CITY_TRANSFER.")
		var spoof_begin := chi_s1.get_controller().get_client().begin_city_transfer("shard_01", char1_id, cur_lease, "oakland", "chicago")
		_assert(not spoof_begin.get("ok", true) and String(spoof_begin.get("code", "")) == "ERR_UNAUTHORIZED_CITY_CLAIM", "Chicago peer spoofing Oakland in MSG_BEGIN_CITY_TRANSFER must fail.")

		# 2. Successful Oakland -> Chicago transfer (live TCP + idempotency + concurrency checks mid-transfer):
		var xfer1_req_id := "req_oak_to_chi_tcp_1"
		var xfer1_resp := oak_client1.transfer_city(char1_id, "chicago", {}, xfer1_req_id)
		_assert(xfer1_resp.get("ok", false), "Oakland->Chicago transfer failed: %s" % xfer1_resp.get("error", ""))
		var xfer1_data: Dictionary = xfer1_resp["data"].get("transfer", {}) if xfer1_resp.get("ok", false) else {}
		var xfer1_ticket := String(xfer1_data.get("transfer_ticket", ""))
		var xfer1_json := JSON.stringify(xfer1_resp)
		_assert(String(xfer1_data["shard_id"]) == "shard_01" and String(xfer1_data["from_city_id"]) == "oakland" and String(xfer1_data["to_city_id"]) == "chicago", "Transfer route metadata mismatch.")
		_assert(int(xfer1_data["destination_port"]) == chi1_port, "Expected Chicago listen port in transfer response.")
		_assert(xfer1_json.find("lease_id") == -1 and xfer1_json.find("account_id") == -1 and xfer1_json.find(secret) == -1, "Transfer client payload must not expose lease_id, account_id, or internal secret.")

		# Source session must NO LONGER be active once transfer begins (no double ownership!).
		_assert(not oak_s1.get_spawn_manager().has_active_player(char1_id), "Oakland must not own char1 once transfer began.")
		_assert(oak_s1.get_spawn_manager().get_active_player_count() == 1, "Only char2 should remain active in Oakland.")

		# Duplicate transfer request from same client & competing transfer / duplicate login while transferring:
		var dup_xfer_client := oak_client1.transfer_city(char1_id, "chicago")
		_assert(not dup_xfer_client.get("ok", true) and String(dup_xfer_client.get("code", "")) == "ERR_TRANSFER_IN_PROGRESS", "Duplicate client transfer while in progress must fail cleanly.")
		var dup_login_same := lobby1.request_join_ticket(char1_id, "shard_01", "oakland")
		_assert(not dup_login_same.get("ok", true) and String(dup_login_same.get("code", "")) == "ERR_DUPLICATE_LOGIN", "Duplicate login on char1 during transfer must fail.")
		var dup_login_alt := lobby1.request_join_ticket(char1_alt_id, "shard_02", "chicago")
		_assert(not dup_login_alt.get("ok", true) and String(dup_login_alt.get("code", "")) == "ERR_DUPLICATE_LOGIN", "Duplicate login on account alt during transfer must fail.")

		# Gateway competing begin with new request_id fails (ERR_LEASE_NOT_ACTIVE), while exact same request_id idempotently replays without double-debiting bank/cash!
		var competing_gw_begin := oak_s1.get_controller().begin_player_transfer(char1_id, cur_lease, "chicago", {}, "req_competing_begin")
		_assert(not competing_gw_begin.get("ok", true) and String(competing_gw_begin.get("code", "")) == "ERR_LEASE_NOT_ACTIVE", "Competing begin transfer on Gateway must fail.")
		var idem_gw_replay := oak_s1.get_controller().begin_player_transfer(char1_id, cur_lease, "chicago", {"delta_cash_cents": 8500}, xfer1_req_id)
		_assert(idem_gw_replay.get("ok", false) and bool(idem_gw_replay["data"].get("idempotent_replay", false)), "Exact request_id retry must replay idempotently without re-applying delta_cash_cents.")

		# Cross-shard claim attempt & wrong-destination city claim attempt on transfer ticket must fail:
		var cross_shard_claim := chi_s2.get_controller().claim_player_ticket(xfer1_ticket)
		_assert(not cross_shard_claim.get("ok", true) and String(cross_shard_claim.get("code", "")) == "ERR_DESTINATION_MISMATCH", "shard_02 Chicago must fail claiming shard_01 transfer ticket.")
		var wrong_city_claim := oak_s1.get_controller().claim_player_ticket(xfer1_ticket)
		_assert(not wrong_city_claim.get("ok", true) and String(wrong_city_claim.get("code", "")) == "ERR_DESTINATION_MISMATCH", "Source city Oakland must fail claiming Chicago-bound transfer ticket.")

		# Client disconnects from Source Oakland cleanly (must NOT release Gateway's 'transferring' lease) & enters Chicago!
		oak_client1.disconnect_from_city()
		_pump_nodes(gw, node_list)
		_assert(chi_wrong_shard_client.connect_to_city("127.0.0.1", chi2_port).get("ok", false), "chi_s2 connect failed.")
		_assert(not chi_wrong_shard_client.enter_city(xfer1_ticket).get("ok", true), "Wrong-shard city entry with shard_01 ticket must fail.")
		chi_wrong_shard_client.disconnect_from_city()

		_assert(chi_client1.connect_to_city("127.0.0.1", int(xfer1_data.get("destination_port", chi1_port))).get("ok", false), "Destination Chicago connect failed.")
		var chi_arrive := chi_client1.enter_city(xfer1_ticket)
		_assert(chi_arrive.get("ok", false), "Chicago destination enter failed: %s" % chi_arrive.get("error", ""))
		if chi_arrive.get("ok", false):
			var chi_spawn: Dictionary = chi_arrive["data"]["spawn"]
			_assert(int(chi_spawn["identity"]["character_id"]) == char1_id and String(chi_spawn["identity"]["name"]) == "Calumet_Cal", "Transferred character identity mismatch in Chicago.")
			_assert(String(chi_spawn["location"]["shard_id"]) == "shard_01" and String(chi_spawn["location"]["city_id"]) == "chicago", "Transferred location mismatch in Chicago.")
			_assert(int(chi_spawn["character_state"]["cash_cents"]) == 48500, "Cash delta (+8500) must carry across Oakland->Chicago transfer (got %s)." % str(chi_spawn["character_state"]["cash_cents"]))
			_assert(int(chi_spawn["character_state"]["bank_cents"]) == 140000, "Bank delta (-10000) must carry cleanly once (no replay duplicate).")
			_assert(int(chi_spawn["character_state"]["heat_level"]) == 5 and int(chi_spawn["character_state"]["reputation_score"]) == 42, "Chicago city heat/reputation state must restore cleanly on arrival.")
			_assert(String(chi_spawn["character_state"]["career_id"]) == "syndicate_test_key" and String(chi_spawn["character_state"]["career_rank_key"]) == "rank_key_1", "Career fields must be preserved across transfer.")
			_assert(String(chi_spawn["character_state"]["influence_state_json"]) == "{\"oakland_district\":3,\"chicago_ward\":2}", "Influence JSON must be preserved.")
			_assert(String(chi_spawn["character_state"]["city_data_json"]) == "{\"chi_stash\":\"union_station\"}", "Chicago city_data must be preserved.")
			_assert(is_equal_approx(float(chi_spawn["location"]["spawn_position"]["x"]), -22.5) and is_equal_approx(float(chi_spawn["location"]["spawn_position"]["z"]), 19.75), "Chicago persisted coords must restore on arrival.")
			_assert(chi_s1.get_spawn_manager().has_active_player(char1_id), "Chicago session must now be active.")
			_assert(not oak_s1.get_spawn_manager().has_active_player(char1_id), "Oakland session must stay inactive.")

		# Replayed transfer ticket must be rejected by Chicago!
		var replay_chi_client := CityEntryClient.new()
		replay_chi_client.set_pump_callback(pump)
		_assert(replay_chi_client.connect_to_city("127.0.0.1", chi1_port).get("ok", false), "Replay client connect failed.")
		_assert(not replay_chi_client.enter_city(xfer1_ticket).get("ok", true), "Replayed transfer ticket must be rejected.")
		replay_chi_client.set_pump_callback(Callable())
		replay_chi_client.disconnect_from_city()

		# 3. Reverse direction: Chicago -> Oakland transfer!
		# Stage Chicago progress updates first so leaving Chicago commits Chicago's new state before returning to Oakland.
		_assert(chi_s1.get_spawn_manager().stage_authoritative_state_patch(char1_id, {
			"pos_x": -55.0,
			"pos_y": 0.5,
			"pos_z": 77.5,
			"heat_level": 7,
			"reputation_score": 55,
			"delta_cash_cents": 12000,
			"ledger_reason": "chicago_pre_return_sync",
			"city_data": {"chi_stash": "navy_pier"}
		}).get("ok", false), "Failed staging Chicago authoritative patch.")

		var xfer2_resp := chi_client1.transfer_city(char1_id, "oakland")
		_assert(xfer2_resp.get("ok", false), "Chicago->Oakland transfer failed: %s" % xfer2_resp.get("error", ""))
		var xfer2_data: Dictionary = xfer2_resp["data"].get("transfer", {}) if xfer2_resp.get("ok", false) else {}
		_assert(not chi_s1.get_spawn_manager().has_active_player(char1_id), "Chicago must not own char1 after reverse transfer began.")
		chi_client1.disconnect_from_city()
		_pump_nodes(gw, node_list)

		_assert(oak_return_client.connect_to_city("127.0.0.1", int(xfer2_data.get("destination_port", oak1_port))).get("ok", false), "Return Oakland connect failed.")
		var oak_arrive := oak_return_client.enter_city(String(xfer2_data.get("transfer_ticket", "")))
		_assert(oak_arrive.get("ok", false), "Oakland destination arrival failed: %s" % oak_arrive.get("error", ""))
		if oak_arrive.get("ok", false):
			var oak_spawn: Dictionary = oak_arrive["data"]["spawn"]
			_assert(String(oak_spawn["location"]["city_id"]) == "oakland" and String(oak_spawn["location"]["shard_id"]) == "shard_01", "Return location mismatch.")
			_assert(int(oak_spawn["character_state"]["cash_cents"]) == 60500, "Cumulative cash (48500+12000) must preserve across round-trip.")
			_assert(int(oak_spawn["character_state"]["heat_level"]) == 6 and int(oak_spawn["character_state"]["reputation_score"]) == 29, "Oakland heat/rep checkpointed in step 2 must restore cleanly on return.")
			_assert(String(oak_spawn["character_state"]["city_data_json"]) == "{\"oak_dock\":\"pier_9\"}", "Oakland city_data checkpointed in step 2 must restore.")
			_assert(is_equal_approx(float(oak_spawn["location"]["spawn_position"]["x"]), 64.5) and is_equal_approx(float(oak_spawn["location"]["spawn_position"]["z"]), -31.25), "Oakland checkpointed coordinates must restore.")
			_assert(oak_s1.get_spawn_manager().has_active_player(char1_id) and not chi_s1.get_spawn_manager().has_active_player(char1_id), "Only Oakland must hold active session after return.")

		# Verify Chicago state also remained persisted in Gateway DB after leaving Chicago!
		var post_rt_snap := gw.get_character_service().get_character_snapshot(char1_id)
		_assert(post_rt_snap.get("ok", false), "Snapshot read failed.")
		var chi_persisted: Dictionary = post_rt_snap["character"]["city_states"]["chicago"]
		_assert(int(chi_persisted["heat_level"]) == 7 and is_equal_approx(float(chi_persisted["pos_x"]), -55.0) and String(chi_persisted["city_data_json"]) == "{\"chi_stash\":\"navy_pier\"}", "Chicago updates made before return must remain persisted.")

		# 4. Destination disconnect during handoff:
		# Subcase A: Destination goes offline AFTER transfer_city returned ticket, BEFORE claim -> Source aborts & restores cleanly!
		var xfer_abort_resp := oak_return_client.transfer_city(char1_id, "chicago")
		_assert(xfer_abort_resp.get("ok", false), "Transfer before destination drop failed.")
		var aborted_ticket := String(xfer_abort_resp["data"]["transfer"]["transfer_ticket"])
		_assert(not oak_s1.get_spawn_manager().has_active_player(char1_id), "Oakland cleared active player on transfer out.")

		chi_s1.shutdown() # Destination drops right before client claims!
		_pump_nodes(gw, node_list)
		_assert(not gw.get_city_registry().is_city_available("shard_01", "chicago"), "Chicago must be unavailable.")

		var ab_restore := oak_return_client.abort_transfer(char1_id)
		_assert(ab_restore.get("ok", false) and bool(ab_restore["data"].get("restored", false)), "Source abort/restore failed: %s" % ab_restore.get("error", ""))
		_assert(oak_s1.get_spawn_manager().has_active_player(char1_id), "char1 must be restored to active Oakland session.")
		var db_after_abort := gw.get_character_service().get_character_snapshot(char1_id)
		_assert(String(db_after_abort["character"]["current_city_id"]) == "oakland", "Character city must remain oakland after abort.")

		# Even after Chicago restarts, the aborted ticket must NOT work!
		_assert(_restart_city(chi_s1, pump).get("ok", false), "Chicago restart after abort failed.")
		_assert(not chi_s1.get_controller().claim_player_ticket(aborted_ticket).get("ok", true), "Aborted transfer ticket must be permanently invalidated.")

		# Subcase B: Destination disconnects AND client also dropped Source -> Gateway recover_transfer recovers stranded lease!
		var xfer_stranded_resp := oak_return_client.transfer_city(char1_id, "chicago")
		_assert(xfer_stranded_resp.get("ok", false), "Transfer before stranded test failed.")
		oak_return_client.disconnect_from_city()
		_pump_nodes(gw, node_list)
		# Wait — while Chicago IS online, recover_transfer must reject (cannot hijack live in-progress transfer)!
		var rec_blocked := lobby1.recover_transfer(char1_id)
		_assert(not rec_blocked.get("ok", true) and String(rec_blocked.get("code", "")) == "ERR_TRANSFER_IN_PROGRESS", "Gateway must refuse recover_transfer while destination Chicago is ONLINE.")
		# Now Chicago drops!
		chi_s1.shutdown()
		_pump_nodes(gw, node_list)
		var rec_ok := lobby1.recover_transfer(char1_id)
		_assert(rec_ok.get("ok", false) and bool(rec_ok["data"].get("recovered", false)), "Gateway stranded recovery failed: %s" % rec_ok.get("error", ""))
		_assert(String(rec_ok["data"]["current_city_id"]) == "oakland", "Recovered stranded character must remain in oakland.")
		_assert(_restart_city(chi_s1, pump).get("ok", false), "Chicago restart failed.")

		# Spawn char1 back into Oakland cleanly after recovery.
		_assert(_spawn_via_lobby(lobby1, recover_lobby_entry, char1_id, "shard_01", "oakland").get("ok", false), "Re-enter Oakland after recovery failed.")

		# 5. Expired transfer authorization rejected & character not stranded:
		var t_now := int(Time.get_unix_time_from_system())
		var xfer_exp_resp := recover_lobby_entry.transfer_city(char1_id, "chicago")
		_assert(xfer_exp_resp.get("ok", false), "Transfer for expiry test failed.")
		recover_lobby_entry.disconnect_from_city()
		_pump_nodes(gw, node_list)
		var exp_ticket := String(xfer_exp_resp["data"]["transfer"]["transfer_ticket"])
		var chi_peer := String(gw.get_city_registry().get_node_info("shard_01", "chicago").get("peer_id", ""))
		var exp_claim := gw.handle_request(
			GatewayProtocol.make_request(
				GatewayProtocol.MSG_CLAIM_JOIN_TICKET,
				GatewayProtocol.build_claim_ticket_payload(exp_ticket, "shard_01", "chicago"),
				"shard_01",
				"chicago",
				"",
				-1,
				secret
			),
			chi_peer,
			t_now + 30
		)
		_assert(not exp_claim.get("ok", true) and String(exp_claim.get("code", "")) == "ERR_TICKET_EXPIRED", "Expired transfer ticket claim must return ERR_TICKET_EXPIRED.")
		var snap_exp := gw.get_character_service().get_character_snapshot(char1_id)
		_assert(String(snap_exp["character"]["current_city_id"]) == "oakland", "Expired transfer must keep character safely in oakland.")

		# 6. Source disconnect DURING handoff (after begin_city_transfer committed to Gateway -> Destination STILL succeeds!):
		_assert(_spawn_via_lobby(lobby1, oak_client_src_drop, char1_id, "shard_01", "oakland").get("ok", false), "Spawn before source disconnect test failed.")
		var xfer_src_drop := oak_client_src_drop.transfer_city(char1_id, "chicago")
		_assert(xfer_src_drop.get("ok", false), "Transfer before source disconnect failed.")
		oak_client_src_drop.disconnect_from_city()
		oak_s1.get_controller().simulate_unexpected_disconnect() # Source Oakland drops mid-handoff!
		_pump_nodes(gw, node_list)
		_assert(chi_client_src_drop.connect_to_city("127.0.0.1", chi1_port).get("ok", false), "Chicago connect after source drop failed.")
		var arr_src_drop := chi_client_src_drop.enter_city(String(xfer_src_drop["data"]["transfer"]["transfer_ticket"]))
		_assert(arr_src_drop.get("ok", false), "Destination Chicago must still complete transfer even if source Oakland dropped mid-handoff.")
		_assert(chi_client_src_drop.leave_city(char1_id).get("ok", false), "Leave after source-drop transfer failed.")
		chi_client_src_drop.disconnect_from_city()
		_assert(oak_s1.reconnect().get("ok", false), "Oakland reconnect failed.")

		# 7. Failed destination spawn preparation does NOT duplicate or lose character!
		_assert(_spawn_via_lobby(lobby1, oak_client_fail_spawn, char1_id, "shard_01", "chicago").get("ok", false), "Re-enter Chicago before failed dest spawn test failed.")
		var xfer_fail_spawn := oak_client_fail_spawn.transfer_city(char1_id, "oakland")
		_assert(xfer_fail_spawn.get("ok", false), "Transfer Chicago->Oakland for failed spawn test failed.")
		oak_client_fail_spawn.disconnect_from_city()
		_pump_nodes(gw, node_list)

		oak_s1.get_spawn_manager().set_post_claim_test_hook(func(claim_data: Dictionary) -> Dictionary:
			var tampered := claim_data.duplicate(true)
			var ch: Dictionary = (tampered["character"] as Dictionary).duplicate(true)
			ch["cash_cents"] = -500
			tampered["character"] = ch
			return tampered
		)
		_assert(chi_client_fail_spawn.connect_to_city("127.0.0.1", oak1_port).get("ok", false), "Connect to Oakland for fail-spawn test failed.")
		var failed_dest_enter := chi_client_fail_spawn.enter_city(String(xfer_fail_spawn["data"]["transfer"]["transfer_ticket"]))
		_assert(not failed_dest_enter.get("ok", true), "Corrupted post-claim snapshot must fail Oakland destination spawn.")
		oak_s1.get_spawn_manager().set_post_claim_test_hook(Callable())
		chi_client_fail_spawn.disconnect_from_city()
		_assert(not oak_s1.get_spawn_manager().has_active_player(char1_id) and not chi_s1.get_spawn_manager().has_active_player(char1_id), "Failed destination spawn must leave 0 active city sessions for char1.")

		var post_fail_snap := gw.get_character_service().get_character_snapshot(char1_id)
		_assert(post_fail_snap.get("ok", false) and int(post_fail_snap["character"]["cash_cents"]) == 60500, "Failed destination spawn must preserve character and persisted cash=60500.")
		# Clean recovery entry into current_city_id after failed spawn rollback:
		_assert(_spawn_via_lobby(lobby1, oak_client_restart, char1_id, "shard_01", String(post_fail_snap["character"]["current_city_id"])).get("ok", false), "Player must be able to re-enter normally after failed spawn lease rollback.")

		# 8. Gateway restart & transfer recovery:
		# Note: oak_client_restart currently holds char1 in Oakland; start transfer Oakland -> Chicago,
		# then shut down & restart Gateway BEFORE Chicago claims!
		var xfer_gw_restart := oak_client_restart.transfer_city(char1_id, "chicago")
		_assert(xfer_gw_restart.get("ok", false), "Transfer before Gateway restart failed.")
		oak_client_restart.disconnect_from_city()

		# Cleanly leave bystander char2 before shutdown
		_assert(oak_client2.leave_city(char2_id).get("ok", false), "Bystander leave failed.")
		oak_client2.disconnect_from_city()
		lobby1.disconnect_from_gateway()
		lobby2.disconnect_from_gateway()
		_assert(gw.shutdown().get("ok", false), "Gateway shutdown failed.")

		var gw2 := GatewayServer.new()
		var gw2_port := _pick_free_port(18400)
		cfg.listen_port = gw2_port
		_assert(gw2.startup(cfg).get("ok", false), "Gateway restart failed: %s" % gw2.get_last_error())
		active_gw["gw"] = gw2
		for n: CitySimulationNode in node_list:
			_assert(n.reconnect(gw2_port).get("ok", false), "City %s/%s reconnect on gw2 failed: %s" % [n.get_shard_id(), n.get_city_id(), n.get_last_error()])

		# Unexpired in-flight transfer ticket survives Gateway restart & completes seamlessly into Chicago!
		_assert(chi_client_restart.connect_to_city("127.0.0.1", chi1_port).get("ok", false), "Post-restart Chicago connect failed.")
		var post_restart_arrive := chi_client_restart.enter_city(String(xfer_gw_restart.get("data", {}).get("transfer", {}).get("transfer_ticket", "")))
		_assert(post_restart_arrive.get("ok", false), "In-flight transfer must survive Gateway restart: %s" % post_restart_arrive.get("error", ""))
		if post_restart_arrive.get("ok", false):
			_assert(int(post_restart_arrive["data"]["spawn"]["character_state"]["cash_cents"]) == 60500, "Cash must persist across Gateway-restart transfer recovery.")
		_assert(chi_client_restart.leave_city(char1_id).get("ok", false), "Post-restart leave failed.")
		chi_client_restart.disconnect_from_city()

		# Also verify Gateway maintenance/recovery when a transferring ticket expires before claim:
		var lobby_exp_rec := GatewayLobbyClient.new()
		lobby_exp_rec.set_pump_callback(pump)
		_assert(lobby_exp_rec.connect_to_gateway("127.0.0.1", gw2_port).get("ok", false), "Exp-rec lobby connect failed.")
		_assert(lobby_exp_rec.login("XferUser1", "PassXfer!1929").get("ok", false), "Exp-rec lobby login failed.")
		_assert(_spawn_via_lobby(lobby_exp_rec, recover_client, char1_id, "shard_01", "chicago").get("ok", false), "Spawn before expired recovery check failed.")
		var xfer_to_expire := recover_client.transfer_city(char1_id, "oakland")
		_assert(xfer_to_expire.get("ok", false), "Transfer before expiry sweep failed.")
		recover_client.disconnect_from_city()
		_pump_nodes(gw2, node_list)
		var maint := gw2.tick_maintenance(int(Time.get_unix_time_from_system()) + 20)
		_assert(maint.get("ok", false) and int(maint.get("cleared_leases", 0)) >= 1, "Expired in-flight transfer lease must be purged by Gateway maintenance.")
		var snap_post_maint := gw2.get_character_service().get_character_snapshot(char1_id)
		_assert(snap_post_maint.get("ok", false) and String(snap_post_maint["character"]["current_city_id"]) == "chicago", "Expired transfer must keep character safely persisted in source city chicago.")
		lobby_exp_rec.set_pump_callback(Callable())
		lobby_exp_rec.disconnect_from_gateway()

		# Final clean account check via lobby after Gateway restart
		var lobby_final := GatewayLobbyClient.new()
		lobby_final.set_pump_callback(pump)
		_assert(lobby_final.connect_to_gateway("127.0.0.1", gw2_port).get("ok", false), "Final lobby connect failed.")
		_assert(lobby_final.login("XferUser1", "PassXfer!1929").get("ok", false), "Final lobby login failed.")
		var final_jt := lobby_final.request_join_ticket(char1_id, "shard_01", "chicago")
		_assert(final_jt.get("ok", false), "Character must be cleanly playable in Chicago after round-trip & recovery.")
		_assert(gw2.get_session_service().sweep_expired_leases(int(Time.get_unix_time_from_system()) + 20).get("ok", false), "Final sweep failed.")
		lobby_final.set_pump_callback(Callable())
		lobby_final.disconnect_from_gateway()

		# Cleanup all pump Callables before exit so zero reference cycles leak.
		lobby1.set_pump_callback(Callable())
		lobby2.set_pump_callback(Callable())
		for cl: CityEntryClient in [
			oak_client1, oak_client2, chi_client1, chi_wrong_shard_client, oak_return_client,
			recover_client, oak_client_restart, chi_client_restart, oak_client_src_drop,
			chi_client_src_drop, oak_client_fail_spawn, chi_client_fail_spawn, recover_lobby_entry
		]:
			cl.set_pump_callback(Callable())
			cl.disconnect_from_city()

		for n: CitySimulationNode in node_list:
			n.shutdown()
		active_gw["gw"] = null
		_assert(gw2.shutdown().get("ok", false), "Final Gateway shutdown failed.")

	_cleanup_tree(test_dir)

	if _failures.is_empty():
		print("STAGE 3 CHECKPOINT 7 INTRA-SHARD CITY TRANSFER TEST PASSED.")
		quit(0)
	else:
		printerr("STAGE 3 CHECKPOINT 7 INTRA-SHARD CITY TRANSFER TEST FAILED (%d failures)." % _failures.size())
		quit(1)
