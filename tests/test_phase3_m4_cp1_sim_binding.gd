extends SceneTree
## Phase 3 Milestone 4 — CP1 Verification:
## SimProtocol binary codecs, MTU chunking, independent self state per chunk,
## opaque runtime entity_id isolation, single-use SHA-256 sim_token bind, replay/grace eviction,
## and CityConfig/CityEntryProtocol updates.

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


func _pick_free_port(start_port: int = 18800) -> int:
	for port: int in range(start_port, start_port + 120):
		var probe := TCPServer.new()
		if probe.listen(port, "127.0.0.1") == OK:
			probe.stop()
			return port
	return start_port


func _pump_all(gw: GatewayServer, oak: OaklandCityNode) -> void:
	gw.poll_network()
	if oak != null and oak.is_running():
		oak.get_spawn_manager().poll_clients()


func _run() -> void:
	print("=== Phase 3 Milestone 4 CP1: SimProtocol & Session Binding Test ===")

	# 1. Input binary codec + sanitization
	var enc_in := SimProtocol.encode_input_cmd(42, Vector2(4.0, -3.0), PI * 2.5, SimProtocol.BTN_SPRINT | SimProtocol.BTN_JUMP)
	_assert(enc_in.size() == SimProtocol.INPUT_PACKET_FIXED_BYTES, "INPUT_CMD must be exactly 21 bytes")
	var dec_in := SimProtocol.decode_input_cmd(enc_in)
	_assert(dec_in.get("ok", false), "Valid INPUT_CMD must decode")
	_assert(int(dec_in.get("seq", 0)) == 42, "Sequence number must round-trip")
	_assert((dec_in.get("move_axes", Vector2.ZERO) as Vector2).length() <= 1.001, "Move vector must clamp to unit circle")
	_assert(int(dec_in.get("buttons", 0)) == (SimProtocol.BTN_SPRINT | SimProtocol.BTN_JUMP), "Button flags must round-trip")

	var bad_nan := enc_in.duplicate()
	bad_nan.encode_float(6, NAN)
	_assert(not SimProtocol.decode_input_cmd(bad_nan).get("ok", true), "NaN float in INPUT_CMD must reject")
	var bad_short := enc_in.slice(0, 12)
	_assert(not SimProtocol.decode_input_cmd(bad_short).get("ok", true), "Truncated INPUT_CMD must reject")
	var bad_flags := enc_in.duplicate()
	bad_flags[18] = 0x80
	_assert(not SimProtocol.decode_input_cmd(bad_flags).get("ok", true), "Invalid button bits in INPUT_CMD must reject")

	# 2. Wrap-safe sequence ordering
	_assert(SimProtocol.is_seq_newer(10, 5), "seq 10 > 5")
	_assert(not SimProtocol.is_seq_newer(5, 10), "seq 5 not > 10")
	_assert(SimProtocol.is_seq_newer(1, 0xFFFFFFFF), "Wraparound seq 1 > 0xFFFFFFFF")

	# 3. Independent snapshot chunking strictly <= MAX_ENET_PACKET_BYTES
	var self_st := {
		"entity_id": 100501,
		"pos": Vector3(1.25, 0.18, -4.5),
		"vel": Vector3(4.4, 0.0, 0.0),
		"yaw": 1.1,
		"flags": SimProtocol.STATE_GROUNDED | SimProtocol.STATE_SPRINTING
	}
	var remotes: Array = []
	for i: int in range(48):
		remotes.append({
			"entity_id": 200000 + i,
			"pos": Vector3(float(i), 0.18, -2.0),
			"vel": Vector3(0.0, 0.0, 1.5),
			"yaw": -0.5,
			"flags": SimProtocol.STATE_GROUNDED
		})
	var chunks := SimProtocol.build_snapshot_chunks(99, 42, false, self_st, remotes)
	_assert(chunks.size() == 2, "48 remotes (cap 32/chunk) must split into 2 chunks, got %d" % chunks.size())
	var seen_remotes := 0
	for c_idx: int in range(chunks.size()):
		var pkt := chunks[c_idx]
		_assert(pkt.size() <= SimProtocol.MAX_ENET_PACKET_BYTES, "Chunk %d size %d exceeds MTU budget" % [c_idx, pkt.size()])
		var dec_c := SimProtocol.decode_snapshot_chunk(pkt)
		_assert(dec_c.get("ok", false), "Chunk %d must decode cleanly" % c_idx)
		_assert(int(dec_c.get("ack_seq", 0)) == 42, "Every chunk must independently protect ack_seq")
		var dself: Dictionary = dec_c.get("self_state", {})
		_assert(int(dself.get("entity_id", 0)) == 100501, "Every chunk must carry local authoritative entity_id")
		seen_remotes += (dec_c.get("remotes", []) as Array).size()
	_assert(seen_remotes == 48, "Chunks combined must replicate all 48 AOI entities")

	# Roster batch splitting under MTU cap
	var roster_in: Array = []
	for r_i: int in range(30):
		roster_in.append({"entity_id": 300000 + r_i, "name": "Citizen_%02d_LongName" % r_i, "pos_x": float(r_i), "pos_y": 0.18, "pos_z": 0.0, "yaw": 0.0})
	var roster_pkts := SimProtocol.split_roster_add_batches(roster_in)
	_assert(roster_pkts.size() >= 2, "30 roster entries must split cleanly across reliable packets")
	for rp: PackedByteArray in roster_pkts:
		_assert(rp.size() <= SimProtocol.MAX_ENET_PACKET_BYTES, "Roster chunk exceeded packet limit (%d B)" % rp.size())

	# 4. CityConfig --sim-port & defaults
	var cfg_oak := CityConfig.from_cmdline_args(PackedStringArray(["--city-id=oakland"]))
	_assert(cfg_oak.listen_port == 7110 and cfg_oak.sim_listen_port == 8110, "Default Oakland ports must be 7110 TCP / 8110 UDP")
	var cfg_chi := CityConfig.from_cmdline_args(PackedStringArray(["--city-id=chicago"]))
	_assert(cfg_chi.listen_port == 7120 and cfg_chi.sim_listen_port == 8120, "Default Chicago ports must be 7120 TCP / 8120 UDP")
	var cfg_custom := CityConfig.from_cmdline_args(PackedStringArray(["--city-id=oakland", "--city-port=19010", "--sim-port=21010"]))
	_assert(cfg_custom.validate().get("ok", false) and cfg_custom.sim_listen_port == 21010, "Custom --sim-port override must validate")

	# 5. Live Gateway + Oakland sim_token binding, opaque entity_id, replay rejection, and refresh/expiry
	var test_dir := OS.get_user_data_dir().path_join("test_stage3_m4_cp1_%d" % int(Time.get_unix_time_from_system()))
	_cleanup_tree(test_dir)

	var gw_port := _pick_free_port(18800)
	var oak_port := _pick_free_port(18840)
	var secret := "m4_cp1_secret_1929"

	var gw_cfg := GatewayConfig.new()
	gw_cfg.db_dir = test_dir
	gw_cfg.listen_port = gw_port
	gw_cfg.pbkdf2_iterations = 1000
	gw_cfg.internal_secret = secret
	gw_cfg.city_heartbeat_timeout_sec = 60
	gw_cfg.session_lease_ttl_sec = 45
	gw_cfg.create_shutdown_backup = false

	var gw := GatewayServer.new()
	_assert(gw.startup(gw_cfg).get("ok", false), "Gateway startup failed")

	var oak := OaklandCityNode.new("shard_01", "127.0.0.1", oak_port, "127.0.0.1", gw_port, secret, "oak_cp1", 5)
	var pump := func() -> void:
		_pump_all(gw, oak)
	oak.set_pump_callback(pump)
	_assert(oak.startup().get("ok", false), "Oakland startup failed")

	var lobby := GatewayLobbyClient.new()
	lobby.set_pump_callback(pump)
	_assert(lobby.connect_to_gateway("127.0.0.1", gw_port).get("ok", false), "Lobby connect failed")
	_assert(lobby.register("Cp1Tester", "Cp1Pass!1929").get("ok", false), "Register failed")
	_assert(lobby.login("Cp1Tester", "Cp1Pass!1929").get("ok", false), "Login failed")
	var ch_res := lobby.create_character("OpaqueRunner", "shard_01", "oakland")
	_assert(ch_res.get("ok", false), "Character creation failed")
	var db_char_id := int(ch_res["data"]["character"]["id"])

	var jt := lobby.request_join_ticket(db_char_id, "shard_01", "oakland")
	_assert(jt.get("ok", false), "Join ticket request failed")

	var city_cli := CityEntryClient.new()
	city_cli.set_pump_callback(pump)
	_assert(city_cli.connect_to_city("127.0.0.1", oak_port).get("ok", false), "CityEntryClient connect failed")
	var ent := city_cli.enter_city(String(jt["data"]["join_ticket"]))
	_assert(ent.get("ok", false), "city_enter failed: %s" % ent.get("error", ""))

	var ent_data: Dictionary = ent.get("data", {})
	var spawn_dict: Dictionary = ent_data.get("spawn", {})
	var sim_sess: Dictionary = ent_data.get("sim_session", {})
	_assert(not spawn_dict.get("session", {}).has("lease_id"), "Client spawn payload must NEVER expose lease_id")
	_assert(not spawn_dict.get("identity", {}).has("account_id"), "Client spawn payload must NEVER expose account_id")

	var sim_token := String(sim_sess.get("sim_token", ""))
	var entity_id := int(sim_sess.get("entity_id", 0))
	_assert(sim_token.length() == 64, "sim_token must be 64-char hex CSPRNG bearer")
	_assert(entity_id >= 100000 and entity_id != db_char_id, "Network entity_id (%d) must be opaque and NEVER equal persistent char_id (%d)" % [entity_id, db_char_id])
	_assert(int(sim_sess.get("sim_udp_port", 0)) == CityConfig.derive_sim_port(oak_port), "sim_udp_port mismatch")

	# Verify token is stored hashed on server (raw token absent)
	var sm := oak.get_spawn_manager()
	_assert(not sm._pending_sim_tokens.has(sim_token), "Server must store sha256(sim_token), never plaintext key")
	_assert(sm._pending_sim_tokens.has(SimProtocol.hash_sim_token(sim_token)), "Hashed token must be staged in _pending_sim_tokens")

	# Single-use redeem succeeds once, replay fails immediately
	var bind_ok := sm.redeem_sim_token(sim_token, 7)
	_assert(bind_ok.get("ok", false) and int(bind_ok.get("entity_id", 0)) == entity_id, "First redeem_sim_token must succeed")
	var replay := sm.redeem_sim_token(sim_token, 8)
	_assert(not replay.get("ok", true), "Replaying consumed sim_token must fail immediately")

	# Refresh over owning TCP after simulated UDP disconnect issues rotated token
	sm.mark_enet_disconnected(entity_id)
	var rf_tamper := city_cli._send_and_wait({
		"protocol_version": CityEntryProtocol.PROTOCOL_VERSION,
		"message_type": CityEntryProtocol.MSG_REFRESH_SIM_TOKEN,
		"request_id": "tamper_rf_1",
		"timestamp": int(Time.get_unix_time_from_system()),
		"payload": {"character_id": db_char_id, "sim_token": "forged"}
	})
	_assert(String(rf_tamper.get("code", "")) == "ERR_CLIENT_STATE_TAMPERING", "Tampered refresh request must be rejected")

	var rf_ok := city_cli.refresh_sim_token(db_char_id)
	_assert(rf_ok.get("ok", false), "Owning TCP refresh_sim_token must succeed within grace window")
	var sim_token2 := String(rf_ok["data"]["sim_session"]["sim_token"])
	_assert(sim_token2 != sim_token and sim_token2.length() == 64, "Refreshed sim_token must rotate")
	_assert(sm.redeem_sim_token(sim_token2, 9).get("ok", false), "Rotated sim_token must bind new ENet peer")

	# Gateway-authoritative lease expiration evicts without inventing local validity
	var rec := sm.get_active_player_record(db_char_id)
	var future_past_lease := int(rec.get("expires_at", 0)) + 2
	var evicted := sm.sweep_sim_grace_timeouts(future_past_lease)
	_assert(db_char_id in evicted and not sm.has_active_player(db_char_id), "Expired Gateway lease must evict city session immediately")

	city_cli.disconnect_from_city()
	lobby.disconnect_from_gateway()
	oak.shutdown("test_done")
	gw.shutdown()
	_cleanup_tree(test_dir)
	await process_frame

	if _failures.is_empty():
		print("PASS: Phase 3 Milestone 4 CP1 SimProtocol & Session Binding passed!")
		quit(0)
	else:
		printerr("FAIL COUNT: %d" % _failures.size())
		quit(1)
