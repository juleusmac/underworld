class_name CityEnetServer
extends RefCounted
## Low-level ENetConnection UDP server binding authenticated simulation peers via single-use sim_token,
## enforcing packet limits / anti-flood / timeouts, and streaming AOI roster & independent snapshots.

var _host: ENetConnection = null
var _listening: bool = false
var _listen_host: String = "127.0.0.1"
var _listen_port: int = 0

var _next_peer_id: int = 1
var _peers: Dictionary = {} # enet_peer_id (int) -> Dictionary
var _peer_by_entity: Dictionary = {} # entity_id (int) -> int
var _aoi_rosters: Dictionary = {} # entity_id (int) -> Dictionary (neighbor_eid -> true)
var _last_error: String = ""


func get_last_error() -> String:
	return _last_error


func is_listening() -> bool:
	return _listening and _host != null


func get_listen_port() -> int:
	return _listen_port


func get_bound_peer_count() -> int:
	return _peer_by_entity.size()


func get_connected_peer_count() -> int:
	return _peers.size()


func start(host: String, udp_port: int, max_peers: int = 128) -> Dictionary:
	stop()
	_last_error = ""
	var clean_host := host.strip_edges()
	if clean_host.is_empty():
		clean_host = "127.0.0.1"
	if udp_port < 1 or udp_port > 65535:
		_last_error = "Invalid ENet UDP port: %d" % udp_port
		return {"ok": false, "code": "ERR_INVALID_PORT", "error": _last_error}

	var enet := ENetConnection.new()
	var err := enet.create_host_bound(clean_host, udp_port, max_peers, SimProtocol.CHANNEL_COUNT)
	if err != OK:
		_last_error = "Failed binding ENet UDP server on %s:%d (err=%d)." % [clean_host, udp_port, err]
		return {"ok": false, "code": "ERR_ENET_BIND_FAILED", "error": _last_error}

	_host = enet
	_listening = true
	_listen_host = clean_host
	_listen_port = udp_port
	return {"ok": true, "host": clean_host, "port": udp_port}


func stop() -> void:
	for pid_var: Variant in _peers.keys().duplicate():
		var rec: Dictionary = _peers[pid_var]
		var peer := rec.get("peer") as ENetPacketPeer
		if peer != null:
			peer.peer_disconnect_now()
	_peers.clear()
	_peer_by_entity.clear()
	_aoi_rosters.clear()
	if _host != null:
		_host.destroy()
		_host = null
	_listening = false


func disconnect_entity_peer(entity_id: int, code: String = "ERR_SESSION_ENDED", reason: String = "Session terminated.") -> void:
	_aoi_rosters.erase(entity_id)
	if not _peer_by_entity.has(entity_id):
		return
	var peer_id := int(_peer_by_entity[entity_id])
	_peer_by_entity.erase(entity_id)
	if _peers.has(peer_id):
		var rec: Dictionary = _peers[peer_id]
		var peer := rec.get("peer") as ENetPacketPeer
		if peer != null:
			var notice := SimProtocol.encode_control(SimProtocol.OP_SIM_STATUS, {
				"status": "kicked",
				"code": code,
				"reason": reason
			})
			peer.send(SimProtocol.CH_CONTROL, notice, ENetPacketPeer.FLAG_RELIABLE)
			peer.peer_disconnect_later()
		rec["bound_entity_id"] = 0


func broadcast_sim_status(status: String, code: String = "", reason: String = "") -> void:
	if not is_listening():
		return
	var pkt := SimProtocol.encode_control(SimProtocol.OP_SIM_STATUS, {
		"status": status,
		"code": code,
		"reason": reason
	})
	for eid_var: Variant in _peer_by_entity.keys():
		var pid := int(_peer_by_entity[eid_var])
		if _peers.has(pid):
			var peer := (_peers[pid] as Dictionary).get("peer") as ENetPacketPeer
			if peer != null:
				peer.send(SimProtocol.CH_CONTROL, pkt, ENetPacketPeer.FLAG_RELIABLE)


func poll_network(
	spawn_manager: CitySpawnSessionManager,
	sim_world: CitySimWorld,
	now_ms: int = -1,
	now_ts: int = -1
) -> int:
	if not is_listening():
		return 0
	var ms := now_ms if now_ms >= 0 else Time.get_ticks_msec()
	var ts := now_ts if now_ts >= 0 else int(Time.get_unix_time_from_system())
	var events_handled := 0

	for _step: int in range(512):
		var ev := _host.service(0)
		if ev.is_empty():
			break
		var ev_type := int(ev[0])
		if ev_type == ENetConnection.EVENT_NONE:
			break
		events_handled += 1
		var peer := ev[1] as ENetPacketPeer
		match ev_type:
			ENetConnection.EVENT_CONNECT:
				var pid := _next_peer_id
				_next_peer_id += 1
				peer.set_meta("enet_pid", pid)
				_peers[pid] = {
					"peer_id": pid,
					"peer": peer,
					"connected_ms": ms,
					"bound_entity_id": 0,
					"malformed_win_ms": ms,
					"malformed_count": 0
				}
			ENetConnection.EVENT_DISCONNECT:
				var dpid := int(peer.get_meta("enet_pid", 0)) if peer != null and peer.has_meta("enet_pid") else _find_peer_id(peer)
				if dpid > 0 and _peers.has(dpid):
					var rec: Dictionary = _peers[dpid]
					var eid := int(rec.get("bound_entity_id", 0))
					_peers.erase(dpid)
					if eid > 0:
						if int(_peer_by_entity.get(eid, 0)) == dpid:
							_peer_by_entity.erase(eid)
						_aoi_rosters.erase(eid)
						if spawn_manager != null:
							spawn_manager.mark_enet_disconnected(eid, ts)
			ENetConnection.EVENT_RECEIVE:
				var channel := int(ev[3])
				var pkt := peer.get_packet()
				var rpid := int(peer.get_meta("enet_pid", 0)) if peer != null and peer.has_meta("enet_pid") else _find_peer_id(peer)
				if rpid > 0 and _peers.has(rpid):
					_handle_peer_packet(_peers[rpid] as Dictionary, channel, pkt, spawn_manager, sim_world, ms, ts)

	# Kick idle unauthenticated ENet peers beyond 5s timeout
	for pid_var: Variant in _peers.keys().duplicate():
		var pid := int(pid_var)
		var rec: Dictionary = _peers[pid]
		if int(rec.get("bound_entity_id", 0)) <= 0 and ms - int(rec.get("connected_ms", ms)) > SimProtocol.ENET_AUTH_TIMEOUT_MS:
			var p := rec.get("peer") as ENetPacketPeer
			if p != null:
				var err_pkt := SimProtocol.encode_control(SimProtocol.OP_AUTH_SIM_ERR, {
					"code": "ERR_SIM_AUTH_TIMEOUT",
					"error": "Timed out awaiting AUTH_SIM."
				})
				p.send(SimProtocol.CH_CONTROL, err_pkt, ENetPacketPeer.FLAG_RELIABLE)
				p.peer_disconnect_later()
			_peers.erase(pid)

	return events_handled


func _find_peer_id(target_peer: ENetPacketPeer) -> int:
	if target_peer == null:
		return 0
	for pid_var: Variant in _peers.keys():
		if (_peers[pid_var] as Dictionary).get("peer") == target_peer:
			return int(pid_var)
	return 0


func _kick_malformed(rec: Dictionary, code: String, reason: String) -> void:
	var pid := int(rec["peer_id"])
	var eid := int(rec.get("bound_entity_id", 0))
	var peer := rec.get("peer") as ENetPacketPeer
	if eid > 0 and int(_peer_by_entity.get(eid, 0)) == pid:
		_peer_by_entity.erase(eid)
		_aoi_rosters.erase(eid)
	if peer != null:
		var pkt := SimProtocol.encode_control(SimProtocol.OP_AUTH_SIM_ERR if eid <= 0 else SimProtocol.OP_SIM_STATUS, {
			"status": "kicked",
			"code": code,
			"error": reason
		})
		peer.send(SimProtocol.CH_CONTROL, pkt, ENetPacketPeer.FLAG_RELIABLE)
		peer.peer_disconnect_later()
	_peers.erase(pid)


func _record_malformed(rec: Dictionary, now_ms: int, code: String, reason: String) -> void:
	if now_ms - int(rec.get("malformed_win_ms", 0)) >= SimProtocol.MALFORMED_WINDOW_MS:
		rec["malformed_win_ms"] = now_ms
		rec["malformed_count"] = 0
	var cnt := int(rec.get("malformed_count", 0)) + 1
	rec["malformed_count"] = cnt
	if cnt >= SimProtocol.MAX_MALFORMED_STRIKES:
		_kick_malformed(rec, code, reason)


func _handle_peer_packet(
	rec: Dictionary,
	channel: int,
	packet: PackedByteArray,
	spawn_manager: CitySpawnSessionManager,
	sim_world: CitySimWorld,
	now_ms: int,
	now_ts: int
) -> void:
	var peer := rec.get("peer") as ENetPacketPeer
	var pid := int(rec["peer_id"])
	var eid := int(rec.get("bound_entity_id", 0))

	if packet.is_empty() or packet.size() > SimProtocol.MAX_ENET_PACKET_BYTES:
		_record_malformed(rec, now_ms, "ERR_OVERSIZED_PACKET", "Packet size out of bounds.")
		return

	if eid <= 0:
		# Unauthenticated peers may ONLY send valid OP_AUTH_SIM on Channel 0
		if channel != SimProtocol.CH_CONTROL:
			_kick_malformed(rec, "ERR_UNAUTHENTICATED", "Movement packet rejected before AUTH_SIM.")
			return
		var ctrl := SimProtocol.decode_control(packet)
		if not ctrl.get("ok", false) or int(ctrl.get("opcode", 0)) != SimProtocol.OP_AUTH_SIM:
			_kick_malformed(rec, "ERR_UNAUTHENTICATED", "Expected AUTH_SIM handshake packet.")
			return
		var raw_tok := String((ctrl["payload"] as Dictionary).get("sim_token", "")).strip_edges()
		if spawn_manager == null:
			_kick_malformed(rec, "ERR_SERVER_NOT_READY", "Spawn session manager unavailable.")
			return
		var bind_res := spawn_manager.redeem_sim_token(raw_tok, pid, now_ts)
		if not bind_res.get("ok", false):
			var err_pkt := SimProtocol.encode_control(SimProtocol.OP_AUTH_SIM_ERR, {
				"code": String(bind_res.get("code", "ERR_SIM_AUTH_INVALID")),
				"error": String(bind_res.get("error", "Authentication rejected."))
			})
			if peer != null:
				peer.send(SimProtocol.CH_CONTROL, err_pkt, ENetPacketPeer.FLAG_RELIABLE)
				peer.peer_disconnect_later()
			_peers.erase(pid)
			return

		var bound_eid := int(bind_res["entity_id"])
		var spawn_pos: Vector3 = bind_res.get("pos", OaklandBlockSpec.DEFAULT_SPAWN_POS)
		rec["bound_entity_id"] = bound_eid
		_peer_by_entity[bound_eid] = pid
		_aoi_rosters[bound_eid] = {}

		var ok_pos := spawn_pos
		var ok_yaw := 0.0
		var ok_ack_seq := 0
		if sim_world != null:
			if not sim_world.has_actor(bound_eid):
				sim_world.spawn_actor(bound_eid, int(bind_res["character_id"]), String(bind_res["name"]), spawn_pos, 0.0, now_ms)
			var live_st := sim_world.get_entity_snapshot_state(bound_eid)
			if not live_st.is_empty():
				ok_pos = live_st.get("pos", spawn_pos)
				ok_yaw = float(live_st.get("yaw", 0.0))
				ok_ack_seq = int(live_st.get("ack_seq", 0))

		var ok_pkt := SimProtocol.encode_control(SimProtocol.OP_AUTH_SIM_OK, {
			"entity_id": bound_eid,
			"name": String(bind_res["name"]),
			"pos": [ok_pos.x, ok_pos.y, ok_pos.z],
			"yaw": ok_yaw,
			"ack_seq": ok_ack_seq,
			"server_tick": sim_world.get_server_tick() if sim_world != null else 0,
			"server_tick_hz": SimProtocol.SIM_TICK_HZ,
			"paused": sim_world.is_simulation_paused() if sim_world != null else false
		})
		if peer != null:
			peer.send(SimProtocol.CH_CONTROL, ok_pkt, ENetPacketPeer.FLAG_RELIABLE)
		return

	# Authenticated peer packet routing
	if channel == SimProtocol.CH_INPUT:
		if packet.size() > SimProtocol.MAX_INPUT_PACKET_BYTES:
			_record_malformed(rec, now_ms, "ERR_MALFORMED_INPUT", "Input packet exceeded max input size.")
			return
		var dec := SimProtocol.decode_input_cmd(packet)
		if not dec.get("ok", false):
			_record_malformed(rec, now_ms, String(dec.get("code", "ERR_MALFORMED_INPUT")), String(dec.get("error", "Malformed input.")))
			return
		if sim_world != null:
			var qres := sim_world.queue_input(eid, dec, now_ms)
			if qres.get("kick", false):
				_kick_malformed(rec, String(qres.get("code", "ERR_INPUT_FLOOD")), String(qres.get("error", "Input flood.")))
		return

	_record_malformed(rec, now_ms, "ERR_UNEXPECTED_CHANNEL", "Unexpected channel packet from client.")


func broadcast_tick_updates(sim_world: CitySimWorld) -> void:
	if not is_listening() or sim_world == null:
		return
	var aoi_grid := sim_world.get_aoi_grid()
	var tick := sim_world.get_server_tick()
	var paused := sim_world.is_simulation_paused()

	for eid_var: Variant in _peer_by_entity.keys().duplicate():
		var eid := int(eid_var)
		var pid := int(_peer_by_entity[eid])
		if not _peers.has(pid) or not sim_world.has_actor(eid):
			continue
		var peer := (_peers[pid] as Dictionary).get("peer") as ENetPacketPeer
		if peer == null:
			continue

		var prev_set: Dictionary = _aoi_rosters.get(eid, {}) as Dictionary
		var aoi := aoi_grid.compute_visible_for_viewer(eid, prev_set)
		_aoi_rosters[eid] = aoi["next_set"]

		var removed: Array = aoi["removed"]
		if not removed.is_empty():
			for rem_pkt: PackedByteArray in SimProtocol.split_roster_remove_batches(removed):
				peer.send(SimProtocol.CH_CONTROL, rem_pkt, ENetPacketPeer.FLAG_RELIABLE)

		var added: Array = aoi["added"]
		if not added.is_empty():
			var add_entries: Array = []
			for add_id_var: Variant in added:
				var ast := sim_world.get_entity_snapshot_state(int(add_id_var))
				if not ast.is_empty():
					add_entries.append(ast)
			for add_pkt: PackedByteArray in SimProtocol.split_roster_add_batches(add_entries):
				peer.send(SimProtocol.CH_CONTROL, add_pkt, ENetPacketPeer.FLAG_RELIABLE)

		var self_state := sim_world.get_entity_snapshot_state(eid)
		var remote_states: Array = []
		for vis_id_var: Variant in (aoi["visible"] as Array):
			var vst := sim_world.get_entity_snapshot_state(int(vis_id_var))
			if not vst.is_empty():
				remote_states.append(vst)

		var ack_seq := int(self_state.get("ack_seq", 0))
		var chunks := SimProtocol.build_snapshot_chunks(tick, ack_seq, paused, self_state, remote_states)
		for chunk_pkt: PackedByteArray in chunks:
			peer.send(SimProtocol.CH_SNAPSHOT, chunk_pkt, 0) # Unreliable sequenced
