extends SceneTree
## Verification test for Stage 3 Checkpoint 4: TCP authentication, character selection, and join-ticket handshake.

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


func _pick_free_port(start_port: int = 17500) -> int:
	for port: int in range(start_port, start_port + 80):
		var probe := TCPServer.new()
		if probe.listen(port, "127.0.0.1") == OK:
			probe.stop()
			return port
	return start_port


func _make_lobby(gw_port: int, gw: GatewayServer) -> GatewayLobbyClient:
	var lobby := GatewayLobbyClient.new()
	lobby.set_pump_callback(func() -> void:
		gw.poll_network()
	)
	var conn := lobby.connect_to_gateway("127.0.0.1", gw_port)
	_assert(conn.get("ok", false), "Lobby client failed TCP connect: %s" % conn.get("error", ""))
	return lobby


func _make_city(shard_id: String, city_id: String, city_port: int, gw_port: int, secret: String, gw: GatewayServer) -> CityNodeController:
	var node := CityNodeController.new(shard_id, city_id, "127.0.0.1", city_port, "127.0.0.1", gw_port, secret, "%s_%s_cp4" % [shard_id, city_id], 5)
	node.set_pump_callback(func() -> void:
		gw.poll_network()
	)
	return node


func _run() -> void:
	print("=== Stage 3 Checkpoint 4: Auth & Join-Ticket Handshake Test ===")
	var test_dir := OS.get_user_data_dir().path_join("test_stage3_cp4_handshake_%d" % int(Time.get_unix_time_from_system()))
	_cleanup_tree(test_dir)

	var gw_port := _pick_free_port(17500)
	var internal_secret := "secret_city_key_cp4_1929"
	var cfg := GatewayConfig.new()
	cfg.db_dir = test_dir
	cfg.listen_port = gw_port
	cfg.pbkdf2_iterations = 1000
	cfg.internal_secret = internal_secret
	cfg.city_heartbeat_timeout_sec = 60
	cfg.join_ticket_ttl_sec = 5
	cfg.session_lease_ttl_sec = 45
	cfg.create_shutdown_backup = false

	var gw := GatewayServer.new()
	_assert(gw.startup(cfg).get("ok", false), "Gateway startup failed: %s" % gw.get_last_error())

	if gw.is_ready():
		# Start & register Oakland + Chicago on shard_01, plus Oakland on shard_02.
		var oak_s1 := _make_city("shard_01", "oakland", 7311, gw_port, internal_secret, gw)
		var chi_s1 := _make_city("shard_01", "chicago", 7312, gw_port, internal_secret, gw)
		var oak_s2 := _make_city("shard_02", "oakland", 7321, gw_port, internal_secret, gw)
		_assert(oak_s1.connect_and_register().get("ok", false), "shard_01/oakland failed register.")
		_assert(chi_s1.connect_and_register().get("ok", false), "shard_01/chicago failed register.")
		_assert(oak_s2.connect_and_register().get("ok", false), "shard_02/oakland failed register.")

		var lobby1 := _make_lobby(gw_port, gw)
		var lobby2 := _make_lobby(gw_port, gw)

		# 1. Unauthenticated lobby calls rejected.
		_assert(not lobby1.list_shards().get("ok", true), "Unauthenticated list_shards must fail.")
		_assert(not lobby1.list_characters().get("ok", true), "Unauthenticated list_characters must fail.")

		# 2. Account registration through live TCP (never exposes hashes/secrets).
		var reg_ok := lobby1.register("Capone_TCP", "MySecret!1929")
		_assert(reg_ok.get("ok", false), "TCP register failed: %s" % reg_ok.get("error", ""))
		var reg_json := JSON.stringify(reg_ok)
		_assert(reg_json.find("password_hash") == -1 and reg_json.find("password_salt") == -1 and reg_json.find(internal_secret) == -1, "Registration response must never leak hashes/secrets.")

		var reg2 := lobby2.register("Chicago_Joe", "JoePass!1929")
		_assert(reg2.get("ok", false), "Second TCP register failed.")

		# 3. Incorrect password rejection through TCP.
		var bad_login := lobby1.login("Capone_TCP", "WrongPass!999")
		_assert(not bad_login.get("ok", true) and String(bad_login.get("code", "")) == "ERR_INVALID_CREDENTIALS", "Wrong password must fail over TCP.")

		# 4. Successful login through TCP (no hash/secret leaks, token hashed at rest).
		var login1 := lobby1.login("Capone_TCP", "MySecret!1929")
		_assert(login1.get("ok", false), "TCP login failed: %s" % login1.get("error", ""))
		var login_json := JSON.stringify(login1)
		_assert(login_json.find("password_hash") == -1 and login_json.find("password_salt") == -1 and login_json.find(internal_secret) == -1, "Login response must never leak hashes/secrets.")
		_assert(lobby1.is_authenticated(), "Lobby1 must be authenticated.")

		_assert(lobby2.login("Chicago_Joe", "JoePass!1929").get("ok", false), "Lobby2 login failed.")

		# 5. Authenticated shard selection through TCP.
		var shards_res := lobby1.list_shards()
		_assert(shards_res.get("ok", false), "Authenticated list_shards failed: %s" % shards_res.get("error", ""))
		_assert(shards_res["data"]["shards"].size() == 2, "Expected 2 official shards.")

		# 6. Character creation and listing through TCP.
		var create_oak := lobby1.create_character("Oak_Runner", "shard_01", "oakland", {"coat": "black"})
		_assert(create_oak.get("ok", false), "TCP Oakland character creation failed: %s" % create_oak.get("error", ""))
		var oak_char_id := int(create_oak["data"]["character"]["id"])

		var create_alt := lobby1.create_character("Alt_Runner", "shard_02", "oakland")
		_assert(create_alt.get("ok", false), "TCP alt character creation failed.")
		var alt_char_id := int(create_alt["data"]["character"]["id"])

		var create_chi := lobby2.create_character("Chi_Runner", "shard_01", "chicago")
		_assert(create_chi.get("ok", false), "TCP Chicago character creation failed.")
		var chi_char_id := int(create_chi["data"]["character"]["id"])

		var list_res := lobby1.list_characters()
		_assert(list_res.get("ok", false) and list_res["data"]["characters"].size() == 2, "Expected 2 persisted characters for lobby1.")

		# 7. Expired ticket rejection + Interrupted handshake recovery.
		var t_base := int(Time.get_unix_time_from_system())
		var exp_jt := lobby1.request_join_ticket(oak_char_id, "shard_01", "oakland")
		_assert(exp_jt.get("ok", false), "Initial Oakland ticket request failed: %s" % exp_jt.get("error", ""))
		if exp_jt.get("ok", false):
			var exp_data: Dictionary = exp_jt["data"]
			var exp_ticket := String(exp_data.get("join_ticket", ""))
			# Security check: player MUST NOT receive lease_id or internal_secret!
			_assert(not exp_data.has("lease_id"), "Join ticket response to player must NOT expose lease_id.")
			_assert(JSON.stringify(exp_jt).find(internal_secret) == -1, "Join ticket response must NOT expose internal secret.")

			# While ticket is still within TTL, duplicate login must fail!
			var blocked_while_pending := lobby1.request_join_ticket(alt_char_id, "shard_02", "oakland")
			_assert(not blocked_while_pending.get("ok", true) and String(blocked_while_pending.get("code", "")) == "ERR_DUPLICATE_LOGIN", "Pending ticket must prevent duplicate login.")

			# Advance clock past join_ticket_ttl_sec (5s) while within city heartbeat timeout (60s).
			var t_expired := t_base + 10
			var oak_peer := String(gw.get_city_registry().get_node_info("shard_01", "oakland").get("peer_id", ""))
			var exp_claim := gw.handle_request(
				GatewayProtocol.make_request(
					GatewayProtocol.MSG_CLAIM_JOIN_TICKET,
					GatewayProtocol.build_claim_ticket_payload(exp_ticket, "shard_01", "oakland"),
					"shard_01",
					"oakland",
					"",
					-1,
					internal_secret
				),
				oak_peer,
				t_expired
			)
			_assert(not exp_claim.get("ok", true) and String(exp_claim.get("code", "")) == "ERR_TICKET_EXPIRED", "Expired ticket must be rejected (got %s)." % str(exp_claim))

		# Interrupted handshake where client never presents the ticket -> maintenance sweep clears expired lock!
		var abandoned_jt := lobby1.request_join_ticket(oak_char_id, "shard_01", "oakland")
		_assert(abandoned_jt.get("ok", false), "Second Oakland ticket request failed: %s" % abandoned_jt.get("error", ""))
		gw.tick_maintenance(t_base + 20)

		var oak_jt := lobby1.request_join_ticket(oak_char_id, "shard_01", "oakland")
		_assert(oak_jt.get("ok", false), "Fresh Oakland join ticket after interrupted handshake failed: %s" % oak_jt.get("error", ""))
		var oak_ticket := String(oak_jt.get("data", {}).get("join_ticket", ""))
		_assert(int(oak_jt.get("data", {}).get("city_port", 0)) == 7311, "Ticket must return Oakland endpoint port 7311.")

		# 8. Unauthorized city ticket claim rejections.
		# 8a. Player lobby client (no internal_secret) cannot call claim_join_ticket!
		var player_claim_attempt := lobby1.get_transport().claim_join_ticket(oak_ticket, "shard_01", "oakland")
		_assert(not player_claim_attempt.get("ok", true) and String(player_claim_attempt.get("code", "")) == "ERR_UNAUTHORIZED_CITY", "Player client must be blocked from claiming tickets.")

		# 8b. Wrong city node (Chicago on shard_01) trying to claim an Oakland ticket!
		var chi_steal_attempt := chi_s1.claim_player_ticket(oak_ticket)
		_assert(not chi_steal_attempt.get("ok", true), "Chicago city node must not claim an Oakland ticket.")

		# 8c. Wrong shard node (Oakland on shard_02) trying to claim shard_01 Oakland ticket!
		var s2_steal_attempt := oak_s2.claim_player_ticket(oak_ticket)
		_assert(not s2_steal_attempt.get("ok", true), "shard_02 Oakland must not claim shard_01 Oakland ticket.")

		# 8d. Unregistered rogue TCP client WITH internal_secret trying to spoof shard_01/oakland claim!
		var rogue_tcp := GatewayTcpClient.new()
		rogue_tcp.set_internal_secret(internal_secret)
		rogue_tcp.set_pump_callback(func() -> void: gw.poll_network())
		_assert(rogue_tcp.connect_to_gateway("127.0.0.1", gw_port).get("ok", false), "Rogue TCP connect failed.")
		var rogue_claim := rogue_tcp.claim_join_ticket(oak_ticket, "shard_01", "oakland")
		_assert(not rogue_claim.get("ok", true) and String(rogue_claim.get("code", "")) == "ERR_UNAUTHORIZED_CITY_CLAIM", "Unregistered TCP peer must fail ERR_UNAUTHORIZED_CITY_CLAIM.")
		rogue_tcp.disconnect_from_gateway()

		# 9. Valid Oakland ticket claim over TCP + single-use enforcement.
		var oak_claim := oak_s1.claim_player_ticket(oak_ticket)
		_assert(oak_claim.get("ok", false), "Authorized Oakland claim failed: %s" % oak_claim.get("error", ""))
		_assert(int(oak_claim["data"]["character_id"]) == oak_char_id, "Claimed character_id mismatch.")
		_assert(not String(oak_claim["data"].get("lease_id", "")).is_empty(), "Authorized city claim must receive lease_id.")

		var oak_replay := oak_s1.claim_player_ticket(oak_ticket)
		_assert(not oak_replay.get("ok", true), "Single-use ticket replay must fail.")

		# 10. Duplicate login rejection while active in Oakland.
		var dup_alt := lobby1.request_join_ticket(alt_char_id, "shard_02", "oakland")
		_assert(not dup_alt.get("ok", true) and String(dup_alt.get("code", "")) == "ERR_DUPLICATE_LOGIN", "Active session must block alt character login.")

		# 11. Valid Chicago join ticket and claim on shard_01.
		var chi_jt := lobby2.request_join_ticket(chi_char_id, "shard_01", "chicago")
		_assert(chi_jt.get("ok", false), "Chicago join ticket failed: %s" % chi_jt.get("error", ""))
		var chi_claim := chi_s1.claim_player_ticket(String(chi_jt["data"]["join_ticket"]))
		_assert(chi_claim.get("ok", false), "Authorized Chicago claim failed: %s" % chi_claim.get("error", ""))

		# 12. Offline destination rejection: disconnect shard_02 Oakland, then request ticket for alt_char -> must fail ERR_CITY_UNAVAILABLE!
		_assert(lobby1.logout().get("ok", false), "Logout failed.")
		_assert(lobby1.login("Capone_TCP", "MySecret!1929").get("ok", false), "Re-login failed.")
		gw.get_session_service().release_lease(oak_char_id, String(oak_claim["data"]["lease_id"]))
		oak_s2.simulate_unexpected_disconnect()
		gw.poll_network()
		var offline_jt := lobby1.request_join_ticket(alt_char_id, "shard_02", "oakland")
		_assert(not offline_jt.get("ok", true) and String(offline_jt.get("code", "")) == "ERR_CITY_UNAVAILABLE", "Offline destination city must reject join ticket.")

		# 13. Suspended account rejection over live TCP.
		var acct1_id := int(login1["data"]["account_id"])
		_assert(gw.get_auth_service().set_account_status(acct1_id, "suspended").get("ok", false), "Suspend failed.")
		_assert(not lobby1.list_characters().get("ok", true), "Suspended account token must fail list_characters.")
		var susp_login := lobby1.login("Capone_TCP", "MySecret!1929")
		_assert(not susp_login.get("ok", true) and String(susp_login.get("code", "")) == "ERR_ACCOUNT_DISABLED", "Suspended account login must fail over TCP.")

		# 14. Persistence across Gateway restart verified over TCP.
		lobby1.disconnect_from_gateway()
		lobby2.disconnect_from_gateway()
		oak_s1.shutdown()
		chi_s1.shutdown()
		_assert(gw.shutdown().get("ok", false), "Gateway shutdown failed.")

		var gw2 := GatewayServer.new()
		cfg.listen_port = _pick_free_port(17600)
		_assert(gw2.startup(cfg).get("ok", false), "Gateway restart failed: %s" % gw2.get_last_error())
		var lobby2_restart := _make_lobby(cfg.listen_port, gw2)
		_assert(lobby2_restart.login("Chicago_Joe", "JoePass!1929").get("ok", false), "Persisted account login after restart failed.")
		var persisted_chars := lobby2_restart.list_characters()
		_assert(persisted_chars.get("ok", false) and persisted_chars["data"]["characters"].size() == 1, "Persisted character missing after restart.")
		_assert(String(persisted_chars["data"]["characters"][0]["name"]) == "Chi_Runner", "Persisted character name mismatch.")

		lobby2_restart.disconnect_from_gateway()
		_assert(gw2.shutdown().get("ok", false), "Second Gateway shutdown failed.")

	_cleanup_tree(test_dir)

	if _failures.is_empty():
		print("STAGE 3 CHECKPOINT 4 AUTH & JOIN HANDSHAKE TEST PASSED.")
		quit(0)
	else:
		printerr("STAGE 3 CHECKPOINT 4 AUTH & JOIN HANDSHAKE TEST FAILED (%d failures)." % _failures.size())
		quit(1)
