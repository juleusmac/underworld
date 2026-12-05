extends SceneTree
## Phase 3 Milestone 4 — CP2 Verification:
## Headless 30 Hz CitySimWorld collision & kinematics, CityAoiGrid 100-entity MTU caps,
## CityEnetServer AUTH_SIM / anti-cheat input validation / flood / neutral timeout,
## Gateway lease renewal past initial TTL, and bounded fail-closed Gateway outage recovery.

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


func _pick_free_port(start_port: int = 19100) -> int:
	for port: int in range(start_port, start_port + 120):
		var probe := TCPServer.new()
		if probe.listen(port, "127.0.0.1") == OK:
			probe.stop()
			return port
	return start_port


func _pump_city(gw: GatewayServer, oak: OaklandCityNode, step_physics: bool = true, run_city_tick: bool = false) -> void:
	if gw != null and gw.is_ready():
		gw.poll_network()
	if oak != null:
		if run_city_tick:
			oak.poll()
		else:
			oak.get_spawn_manager().poll_clients()
			if oak.get_enet_server().is_listening():
				oak.get_enet_server().poll_network(oak.get_spawn_manager(), oak.get_sim_world())
		if step_physics:
			oak.step_physics_tick(SimProtocol.SIM_TICK_DT)


func _service_enet_pair(client_conn: ENetConnection, gw: GatewayServer, oak: OaklandCityNode, ticks: int = 20) -> Array[Dictionary]:
	var packets: Array[Dictionary] = []
	for _t: int in range(ticks):
		_pump_city(gw, oak, true, true)
		if client_conn != null:
			for _s: int in range(32):
				var ev := client_conn.service(0)
				if ev.is_empty() or int(ev[0]) == ENetConnection.EVENT_NONE:
					break
				var et := int(ev[0])
				if et == ENetConnection.EVENT_RECEIVE:
					var peer := ev[1] as ENetPacketPeer
					var ch := int(ev[3])
					packets.append({"channel": ch, "data": peer.get_packet()})
				elif et == ENetConnection.EVENT_DISCONNECT:
					packets.append({"disconnected": true})
		await physics_frame
	return packets


func _run() -> void:
	print("=== Phase 3 Milestone 4 CP2: Headless 30 Hz Physics, AOI & Lease Safety Test ===")
	var orig_tps := Engine.physics_ticks_per_second
	Engine.physics_ticks_per_second = SimProtocol.SIM_TICK_HZ
	Engine.max_physics_steps_per_frame = 4
	_assert(Engine.physics_ticks_per_second == 30, "Server Godot physics timing must run at exact 30 Hz")

	# 1. Verify CityAoiGrid 100-entity spatial filtering + hysteresis + MTU bounds
	var world_100 := CitySimWorld.new("oakland")
	root.add_child(world_100)
	await physics_frame
	for idx: int in range(100):
		var ring_r := 5.0 + float(idx) * 0.55 # spans 5m .. 59.5m
		var angle := float(idx) * 0.65
		world_100.spawn_actor(100000 + idx, idx + 1, "Mob_%d" % idx, Vector3(cos(angle) * ring_r, 0.2, sin(angle) * ring_r), 0.0)
	var aoi_res := world_100.get_aoi_grid().compute_visible_for_viewer(100000, {})
	_assert((aoi_res["visible"] as Array).size() == SimProtocol.MAX_VISIBLE_REPLICATED_PLAYERS, "100-entity shard must cap AOI per client cleanly to %d" % SimProtocol.MAX_VISIBLE_REPLICATED_PLAYERS)
	var st_self := world_100.get_entity_snapshot_state(100000)
	var rem_list: Array = []
	for rid: Variant in aoi_res["visible"]:
		rem_list.append(world_100.get_entity_snapshot_state(int(rid)))
	var chunks := SimProtocol.build_snapshot_chunks(1, 0, false, st_self, rem_list)
	_assert(chunks.size() == 2, "48 visible entities must split into 2 independent snapshot chunks")
	for ck: PackedByteArray in chunks:
		_assert(ck.size() <= SimProtocol.MAX_ENET_PACKET_BYTES, "Each snapshot chunk must remain <= %d B" % SimProtocol.MAX_ENET_PACKET_BYTES)
	world_100.clear_all_actors()
	world_100.get_parent().remove_child(world_100)
	world_100.free()

	# 2. Boot live Gateway + OaklandCityNode + 30 Hz headless physics
	var test_dir := OS.get_user_data_dir().path_join("test_stage3_m4_cp2_%d" % int(Time.get_unix_time_from_system()))
	_cleanup_tree(test_dir)
	var gw_port := _pick_free_port(19100)
	var oak_port := _pick_free_port(19140)
	var secret := "m4_cp2_secret_1929"

	var gw_cfg := GatewayConfig.new()
	gw_cfg.db_dir = test_dir
	gw_cfg.listen_port = gw_port
	gw_cfg.pbkdf2_iterations = 1000
	gw_cfg.internal_secret = secret
	gw_cfg.city_heartbeat_timeout_sec = 60
	gw_cfg.session_lease_ttl_sec = 10
	gw_cfg.create_shutdown_backup = false

	var gw := GatewayServer.new()
	_assert(gw.startup(gw_cfg).get("ok", false), "Gateway startup failed: %s" % gw.get_last_error())
	if not gw.is_ready():
		Engine.physics_ticks_per_second = orig_tps
		_cleanup_tree(test_dir)
		quit(1)
		return

	var oak := OaklandCityNode.new("shard_01", "127.0.0.1", oak_port, "127.0.0.1", gw_port, secret, "oak_cp2", 2)
	oak.lease_renew_interval_sec = 2
	oak.pose_checkpoint_interval_sec = 2
	oak.gateway_outage_max_grace_sec = 15
	oak.attach_sim_world(root)
	var pump := func() -> void:
		_pump_city(gw, oak, false)
	oak.set_pump_callback(pump)
	_assert(oak.startup().get("ok", false), "Oakland startup failed")
	await physics_frame

	var lobby := GatewayLobbyClient.new()
	lobby.set_pump_callback(pump)
	_assert(lobby.connect_to_gateway("127.0.0.1", gw_port).get("ok", false), "Lobby connect failed")
	_assert(lobby.register("Cp2Runner", "Cp2Pass!1929").get("ok", false), "Register failed")
	_assert(lobby.login("Cp2Runner", "Cp2Pass!1929").get("ok", false), "Login failed")
	var ch_res := lobby.create_character("AuthPhys", "shard_01", "oakland")
	_assert(ch_res.get("ok", false), "Character creation failed")
	var char_id := int(ch_res["data"]["character"]["id"])
	var jt := lobby.request_join_ticket(char_id, "shard_01", "oakland")
	_assert(jt.get("ok", false), "Join ticket failed")

	var city_cli := CityEntryClient.new()
	city_cli.set_pump_callback(pump)
	_assert(city_cli.connect_to_city("127.0.0.1", oak_port).get("ok", false), "City TCP connect failed")
	var ent := city_cli.enter_city(String(jt["data"]["join_ticket"]))
	_assert(ent.get("ok", false), "city_enter failed")
	var sim_sess: Dictionary = ent["data"]["sim_session"]
	var udp_port := int(sim_sess["sim_udp_port"])
	var sim_token := String(sim_sess["sim_token"])
	var entity_id := int(sim_sess["entity_id"])

	# 3. Unauthorized ENet peer sending movement before AUTH_SIM is kicked immediately
	var rogue_enet := ENetConnection.new()
	_assert(rogue_enet.create_host(1, SimProtocol.CHANNEL_COUNT) == OK, "Rogue ENet client create failed")
	var rogue_peer := rogue_enet.connect_to_host("127.0.0.1", udp_port, SimProtocol.CHANNEL_COUNT)
	await _service_enet_pair(rogue_enet, gw, oak, 8)
	var unauth_cmd := SimProtocol.encode_input_cmd(1, Vector2(0, -1), 0.0, 0)
	rogue_peer.send(SimProtocol.CH_INPUT, unauth_cmd, 0)
	var rogue_evts := await _service_enet_pair(rogue_enet, gw, oak, 12)
	var rogue_kicked := false
	for re: Dictionary in rogue_evts:
		if re.get("disconnected", false):
			rogue_kicked = true
		elif re.has("data"):
			var dec := SimProtocol.decode_control(re["data"] as PackedByteArray)
			if dec.get("ok", false) and int(dec["opcode"]) == SimProtocol.OP_AUTH_SIM_ERR:
				rogue_kicked = true
	_assert(rogue_kicked, "Unauthenticated ENet peer sending movement must be rejected/kicked")
	rogue_enet.destroy()

	# 4. Authenticated ENet bind, 30 Hz physics, gravity, sidewalk step-up, wall collision, and jump edge
	var enet_cli := ENetConnection.new()
	_assert(enet_cli.create_host(1, SimProtocol.CHANNEL_COUNT) == OK, "Client ENet create failed")
	var peer := enet_cli.connect_to_host("127.0.0.1", udp_port, SimProtocol.CHANNEL_COUNT)
	await _service_enet_pair(enet_cli, gw, oak, 8)
	peer.send(SimProtocol.CH_CONTROL, SimProtocol.encode_control(SimProtocol.OP_AUTH_SIM, {"sim_token": sim_token}), ENetPacketPeer.FLAG_RELIABLE)
	var auth_evts := await _service_enet_pair(enet_cli, gw, oak, 12)
	var got_auth_ok := false
	for ae: Dictionary in auth_evts:
		if ae.has("data") and int(ae.get("channel", -1)) == SimProtocol.CH_CONTROL:
			var d := SimProtocol.decode_control(ae["data"] as PackedByteArray)
			if d.get("ok", false) and int(d["opcode"]) == SimProtocol.OP_AUTH_SIM_OK:
				got_auth_ok = int((d["payload"] as Dictionary).get("entity_id", 0)) == entity_id
	_assert(got_auth_ok, "Client ENet must receive OP_AUTH_SIM_OK with opaque entity_id")

	# Walk from intersection across NE_Sidewalk curb (+X at z=-8) via INPUT_CMD packets
	var sim_world := oak.get_sim_world()
	_assert(sim_world.has_actor(entity_id), "CitySimWorld must spawn actor upon AUTH_SIM bind")
	var actor_body: CharacterBody3D = (sim_world._actors[entity_id] as Dictionary)["body"] as CharacterBody3D
	actor_body.global_position = Vector3(2.0, 0.05, -8.0)

	var seq := 1
	var latest_snap := {}
	for _f: int in range(42): # ~1.4s at 30 Hz -> crosses curb onto NE_Sidewalk at x=6.0!
		seq += 1
		peer.send(SimProtocol.CH_INPUT, SimProtocol.encode_input_cmd(seq, Vector2(1.0, 0.0), 0.0, 0), 0)
		var rx := await _service_enet_pair(enet_cli, gw, oak, 1)
		for pkt_ev: Dictionary in rx:
			if pkt_ev.has("data") and int(pkt_ev.get("channel", -1)) == SimProtocol.CH_SNAPSHOT:
				var sd := SimProtocol.decode_snapshot_chunk(pkt_ev["data"] as PackedByteArray)
				if sd.get("ok", false):
					latest_snap = sd
	_assert(not latest_snap.is_empty() and int(latest_snap.get("ack_seq", 0)) >= 30, "Snapshot ack_seq must track processed inputs")
	var self_pose: Vector3 = (latest_snap["self_state"] as Dictionary)["pos"]
	_assert(self_pose.x > 6.5 and absf(self_pose.y - OaklandBlockSpec.SIDEWALK_TOP_Y) < 0.05, "Server 30 Hz physics must step cleanly onto NE_Sidewalk (pos=%s)" % [self_pose])

	# Building solid wall check on server: try walking into ApothecaryCorner_NE at x=12.0, z=-36.5
	actor_body.global_position = Vector3(9.5, 0.20, -36.5)
	for _b: int in range(30):
		seq += 1
		peer.send(SimProtocol.CH_INPUT, SimProtocol.encode_input_cmd(seq, Vector2(1.0, 0.0), 0.0, SimProtocol.BTN_SPRINT), 0)
		await _service_enet_pair(enet_cli, gw, oak, 1)
	_assert(actor_body.global_position.x < 11.9, "Server collision shell must block player at ApothecaryCorner_NE wall (x=%.2f)" % actor_body.global_position.x)

	# Neutral-input timeout (> 250ms idle) decelerates velocity to ~0 cleanly
	actor_body.global_position = Vector3(0.0, 0.02, 0.0)
	seq += 1
	peer.send(SimProtocol.CH_INPUT, SimProtocol.encode_input_cmd(seq, Vector2(0.0, -1.0), 0.0, SimProtocol.BTN_SPRINT), 0)
	await _service_enet_pair(enet_cli, gw, oak, 4)
	OS.delay_msec(300)
	await _service_enet_pair(enet_cli, gw, oak, 14)
	_assert(Vector2(actor_body.velocity.x, actor_body.velocity.z).length() < 0.25, "Neutral-input timeout (>250ms) must stop movement cleanly")

	# Input flood protection (> 90 pkts in 1 sec kicks peer)
	var flood_kicked := false
	for _fl: int in range(105):
		seq += 1
		peer.send(SimProtocol.CH_INPUT, SimProtocol.encode_input_cmd(seq, Vector2(0.0, -1.0), 0.0, 0), 0)
	var fl_evts := await _service_enet_pair(enet_cli, gw, oak, 8)
	for fe: Dictionary in fl_evts:
		if fe.get("disconnected", false):
			flood_kicked = true
		elif fe.has("data") and int(fe.get("channel", -1)) == SimProtocol.CH_CONTROL:
			var fd := SimProtocol.decode_control(fe["data"] as PackedByteArray)
			if fd.get("ok", false) and int(fd["opcode"]) == SimProtocol.OP_SIM_STATUS and String((fd["payload"] as Dictionary).get("code", "")) == "ERR_INPUT_FLOOD":
				flood_kicked = true
	_assert(flood_kicked, "Sustained input flood >90 pkt/s must kick ENet peer")
	enet_cli.destroy()
	city_cli.leave_city(char_id)
	city_cli.disconnect_from_city()

	# 5. Gateway lease renewal past initial 10s TTL + bounded Gateway outage pause & eviction!
	var sm := oak.get_spawn_manager()
	var jt2 := lobby.request_join_ticket(char_id, "shard_01", "oakland")
	_assert(jt2.get("ok", false), "Second join ticket failed: %s" % jt2.get("error", ""))
	var city_cli2 := CityEntryClient.new()
	city_cli2.set_pump_callback(pump)
	_assert(city_cli2.connect_to_city("127.0.0.1", oak_port).get("ok", false), "City TCP reconnect failed")
	_assert(city_cli2.enter_city(String(jt2["data"]["join_ticket"])).get("ok", false), "Second city_enter failed")

	var lease_start := int(sm.get_active_player_record(char_id).get("expires_at", 0))
	OS.delay_msec(2100) # Advance real unix clock past lease_renew_interval_sec (2s)
	oak.poll()
	var lease_after_renew := int(sm.get_active_player_record(char_id).get("expires_at", 0))
	_assert(lease_after_renew > lease_start, "Active city lease renewal must extend Gateway expires_at (%d -> %d)" % [lease_start, lease_after_renew])

	# Verify Gateway keeps renewed lease active past the initial lease_start timestamp
	var gw_pop := gw.get_session_service().get_shard_population("shard_01", lease_start + 1)
	_assert(int(gw_pop.get("active_count", 0)) >= 1, "Renewed lease must stay active past initial lease_start (%d)" % lease_start)

	# Simulate Gateway outage -> simulation pauses immediately!
	oak.get_controller().simulate_unexpected_disconnect()
	oak.poll()
	_assert(oak.get_sim_world().is_simulation_paused(), "Gateway outage must immediately pause city simulation")
	_assert(oak.get_spawn_manager().has_active_player(char_id), "Session holds within bounded outage grace before expiry")

	# Exceed Gateway lease expiration during outage -> fails closed without inventing local validity!
	oak.poll(lease_after_renew + 1)
	_assert(not oak.get_spawn_manager().has_active_player(char_id), "Unconfirmed lease past Gateway expires_at must be evicted immediately")

	# 5b. Regression: _simulation_paused queue clear must resync last_received_seq to last_processed_seq
	var pause_sim := CitySimWorld.new("oakland")
	root.add_child(pause_sim)
	await physics_frame
	pause_sim.spawn_actor(555001, 9991, "PauseSeqBot", Vector3(0.0, 0.05, 0.0), 0.0, 1000)
	_assert(pause_sim.queue_input(555001, {"seq": 1, "move_axes": Vector2(-1.0, 0.0), "cam_yaw": 0.0, "buttons": 0}, 1000).get("ok", false), "Pause seq test: queue seq 1 failed")
	pause_sim.step_simulation(SimProtocol.SIM_TICK_DT, {}, 1034)
	for qs: int in range(2, 6):
		_assert(pause_sim.queue_input(555001, {"seq": qs, "move_axes": Vector2(-1.0, 0.0), "cam_yaw": 0.0, "buttons": 0}, 1050 + qs * 10).get("ok", false), "Pause seq test: queue seq %d failed" % qs)
	pause_sim.set_simulation_paused(true)
	pause_sim.step_simulation(SimProtocol.SIM_TICK_DT, {}, 1150)
	var p_actor: Dictionary = pause_sim._actors[555001] as Dictionary
	_assert((p_actor["input_queue"] as Array).is_empty(), "Paused step must discard queued inputs")
	_assert(int(p_actor["last_received_seq"]) == int(p_actor["last_processed_seq"]), "Paused queue clear must sync last_received_seq (%d) == last_processed_seq (%d)" % [int(p_actor["last_received_seq"]), int(p_actor["last_processed_seq"])])
	pause_sim.set_simulation_paused(false)
	var post_pause_res := pause_sim.queue_input(555001, {"seq": int(p_actor["last_processed_seq"]) + 1, "move_axes": Vector2(-1.0, 0.0), "cam_yaw": 0.0, "buttons": 0}, 1200)
	_assert(post_pause_res.get("ok", false), "Input seq immediately after pause resync must be accepted cleanly: %s" % post_pause_res.get("code", ""))
	pause_sim.clear_all_actors()
	pause_sim.get_parent().remove_child(pause_sim)
	pause_sim.free()

	city_cli2.disconnect_from_city()
	lobby.disconnect_from_gateway()
	oak.shutdown("cp2_done")
	gw.shutdown()
	Engine.physics_ticks_per_second = orig_tps
	_cleanup_tree(test_dir)
	await process_frame

	if _failures.is_empty():
		print("PASS: Phase 3 Milestone 4 CP2 Headless Physics, AOI & Lease Safety passed!")
		quit(0)
	else:
		printerr("FAIL COUNT: %d" % _failures.size())
		quit(1)
