class_name CitySimEnetClient
extends RefCounted
## Client-side low-level ENetConnection UDP client for single-use sim_token authentication,
## input transmission, independent snapshot chunk ingestion, and AOI roster tracking.

var _host: ENetConnection = null
var _peer: ENetPacketPeer = null
var _connected: bool = false
var _authenticated: bool = false
var _disconnected: bool = false
var _disconnect_reason: String = ""

var _local_entity_id: int = 0
var _local_name: String = ""
var _initial_pos: Vector3 = Vector3(0.0, 0.5, 0.0)
var _initial_yaw: float = 0.0
var _initial_ack_seq: int = 0
var _server_tick_hz: int = SimProtocol.SIM_TICK_HZ
var _paused: bool = false

var _latest_self_tick: int = 0
var _has_self_snapshot: bool = false
var _latest_self_snapshot: Dictionary = {} # { ack_seq, pos, vel, yaw, flags, server_tick }

var _remote_latest_tick: Dictionary = {} # entity_id (int) -> int
var _pending_remote_states: Dictionary = {} # entity_id (int) -> Dictionary
var _known_roster: Dictionary = {} # entity_id (int) -> Dictionary
var _pending_roster_adds: Array[Dictionary] = []
var _pending_roster_removes: Array[int] = []
var _status_events: Array[Dictionary] = []

var _pump_callback: Callable = Callable()


func set_pump_callback(cb: Callable) -> void:
	_pump_callback = cb


func is_enet_connected() -> bool:
	return _connected and _host != null and _peer != null


func is_sim_authenticated() -> bool:
	return _authenticated and is_enet_connected()


func was_disconnected() -> bool:
	return _disconnected


func get_disconnect_reason() -> String:
	return _disconnect_reason


func get_local_entity_id() -> int:
	return _local_entity_id


func get_local_name() -> String:
	return _local_name


func get_initial_pos() -> Vector3:
	return _initial_pos


func get_initial_yaw() -> float:
	return _initial_yaw


func get_initial_ack_seq() -> int:
	return _initial_ack_seq


func is_simulation_paused() -> bool:
	return _paused


func has_self_snapshot() -> bool:
	return _has_self_snapshot


func get_latest_self_snapshot() -> Dictionary:
	return _latest_self_snapshot


func pop_roster_adds() -> Array[Dictionary]:
	var out := _pending_roster_adds.duplicate()
	_pending_roster_adds.clear()
	return out


func pop_roster_removes() -> Array[int]:
	var out := _pending_roster_removes.duplicate()
	_pending_roster_removes.clear()
	return out


func pop_remote_updates() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for eid_var: Variant in _pending_remote_states.keys():
		out.append(_pending_remote_states[eid_var] as Dictionary)
	_pending_remote_states.clear()
	return out


func pop_status_events() -> Array[Dictionary]:
	var out := _pending_status_events()
	return out


func _pending_status_events() -> Array[Dictionary]:
	var out := _status_events.duplicate()
	_status_events.clear()
	return out


func get_known_roster() -> Dictionary:
	return _known_roster


func disconnect_sim() -> void:
	if _peer != null and _host != null:
		_peer.peer_disconnect_now()
	_peer = null
	if _host != null:
		_host.destroy()
		_host = null
	_connected = false
	_authenticated = false
	_has_self_snapshot = false
	_latest_self_tick = 0
	_latest_self_snapshot.clear()
	_remote_latest_tick.clear()
	_pending_remote_states.clear()
	_known_roster.clear()
	_pending_roster_adds.clear()
	_pending_roster_removes.clear()
	_status_events.clear()


func connect_and_auth(
	sim_host: String,
	sim_udp_port: int,
	sim_token: String,
	timeout_ms: int = 2500
) -> Dictionary:
	disconnect_sim()
	_disconnected = false
	_disconnect_reason = ""

	var clean_host := sim_host.strip_edges()
	var clean_tok := sim_token.strip_edges()
	if clean_host.is_empty() or sim_udp_port < 1 or clean_tok.is_empty():
		return {"ok": false, "code": "ERR_SIM_CONFIG", "error": "Missing simulation host, port, or token."}

	var enet := ENetConnection.new()
	var err := enet.create_host(1, SimProtocol.CHANNEL_COUNT)
	if err != OK:
		return {"ok": false, "code": "ERR_ENET_INIT", "error": "Failed initializing ENet client (err=%d)." % err}

	var peer := enet.connect_to_host(clean_host, sim_udp_port, SimProtocol.CHANNEL_COUNT)
	if peer == null:
		enet.destroy()
		return {"ok": false, "code": "ERR_ENET_CONNECT", "error": "Failed starting ENet peer connection."}

	_host = enet
	_peer = peer

	var sent_auth := false
	var auth_result: Dictionary = {}
	var deadline := Time.get_ticks_msec() + maxi(300, timeout_ms)

	while Time.get_ticks_msec() < deadline:
		if _pump_callback.is_valid():
			_pump_callback.call()
		for _s: int in range(32):
			var ev := _host.service(0)
			if ev.is_empty() or int(ev[0]) == ENetConnection.EVENT_NONE:
				break
			var et := int(ev[0])
			if et == ENetConnection.EVENT_CONNECT:
				_connected = true
				if not sent_auth:
					var auth_pkt := SimProtocol.encode_control(SimProtocol.OP_AUTH_SIM, {"sim_token": clean_tok})
					_peer.send(SimProtocol.CH_CONTROL, auth_pkt, ENetPacketPeer.FLAG_RELIABLE)
					sent_auth = true
			elif et == ENetConnection.EVENT_DISCONNECT:
				_disconnected = true
				_disconnect_reason = "Disconnected during ENet AUTH_SIM handshake."
				disconnect_sim()
				return {"ok": false, "code": "ERR_SIM_DISCONNECTED", "error": _disconnect_reason}
			elif et == ENetConnection.EVENT_RECEIVE:
				var p := ev[1] as ENetPacketPeer
				var ch := int(ev[3])
				var pkt := p.get_packet()
				if ch == SimProtocol.CH_CONTROL:
					var dec := SimProtocol.decode_control(pkt)
					if dec.get("ok", false):
						var op := int(dec["opcode"])
						var pl: Dictionary = dec["payload"]
						if op == SimProtocol.OP_AUTH_SIM_OK:
							_local_entity_id = int(pl.get("entity_id", 0))
							_local_name = String(pl.get("name", "Citizen"))
							var arr: Array = pl.get("pos", [0.0, 0.5, 0.0]) as Array
							if arr.size() >= 3:
								_initial_pos = Vector3(float(arr[0]), float(arr[1]), float(arr[2]))
							_initial_yaw = float(pl.get("yaw", 0.0))
							_initial_ack_seq = int(pl.get("ack_seq", 0))
							_server_tick_hz = int(pl.get("server_tick_hz", SimProtocol.SIM_TICK_HZ))
							_paused = bool(pl.get("paused", false))
							_authenticated = true
							auth_result = {"ok": true, "auth": pl}
							return auth_result
						elif op == SimProtocol.OP_AUTH_SIM_ERR:
							var code := String(pl.get("code", "ERR_SIM_AUTH_FAILED"))
							var msg := String(pl.get("error", "ENet authentication failed."))
							disconnect_sim()
							return {"ok": false, "code": code, "error": msg}
		OS.delay_msec(2)

	disconnect_sim()
	return {"ok": false, "code": "ERR_SIM_AUTH_TIMEOUT", "error": "Timed out during ENet AUTH_SIM."}


func send_input_cmd(seq: int, move_axes: Vector2, cam_yaw: float, buttons: int) -> int:
	if not is_sim_authenticated():
		return ERR_UNCONFIGURED
	var pkt := SimProtocol.encode_input_cmd(seq, move_axes, cam_yaw, buttons)
	return _peer.send(SimProtocol.CH_INPUT, pkt, 0) # Unreliable sequenced


func poll() -> int:
	if _host == null:
		return 0
	var count := 0
	for _s: int in range(128):
		var ev := _host.service(0)
		if ev.is_empty() or int(ev[0]) == ENetConnection.EVENT_NONE:
			break
		count += 1
		var et := int(ev[0])
		if et == ENetConnection.EVENT_DISCONNECT:
			_connected = false
			_authenticated = false
			_disconnected = true
			if _disconnect_reason.is_empty():
				_disconnect_reason = "Simulation UDP connection closed."
			break
		elif et == ENetConnection.EVENT_RECEIVE:
			var p := ev[1] as ENetPacketPeer
			var ch := int(ev[3])
			var pkt := p.get_packet()
			_ingest_packet(ch, pkt)
	return count


func _ingest_packet(channel: int, packet: PackedByteArray) -> void:
	if channel == SimProtocol.CH_CONTROL:
		var ctrl := SimProtocol.decode_control(packet)
		if not ctrl.get("ok", false):
			return
		var op := int(ctrl["opcode"])
		var pl: Dictionary = ctrl["payload"]
		match op:
			SimProtocol.OP_PEER_ROSTER_ADD:
				for item_var: Variant in (pl.get("peers", []) as Array):
					if typeof(item_var) != TYPE_DICTIONARY:
						continue
					var item: Dictionary = item_var as Dictionary
					var eid := int(item.get("entity_id", 0))
					if eid <= 0 or eid == _local_entity_id:
						continue
					var arr: Array = item.get("pos", [0.0, 0.5, 0.0]) as Array
					var pos := Vector3(float(arr[0]), float(arr[1]), float(arr[2])) if arr.size() >= 3 else Vector3.ZERO
					var info := {
						"entity_id": eid,
						"name": String(item.get("name", "Citizen")),
						"pos": pos,
						"yaw": float(item.get("yaw", 0.0))
					}
					_known_roster[eid] = info
					_pending_roster_adds.append(info)
			SimProtocol.OP_PEER_ROSTER_REMOVE:
				for id_var: Variant in (pl.get("entity_ids", []) as Array):
					var rid := int(id_var)
					_known_roster.erase(rid)
					_remote_latest_tick.erase(rid)
					_pending_remote_states.erase(rid)
					_pending_roster_removes.append(rid)
			SimProtocol.OP_SIM_STATUS:
				var st := String(pl.get("status", ""))
				if st == "paused_gateway_sync":
					_paused = true
				elif st == "active":
					_paused = false
				elif st == "kicked":
					_disconnect_reason = String(pl.get("error", pl.get("reason", "Session ended by server.")))
				_status_events.append(pl)
	elif channel == SimProtocol.CH_SNAPSHOT:
		var snap := SimProtocol.decode_snapshot_chunk(packet)
		if not snap.get("ok", false):
			return
		ingest_decoded_snapshot_chunk(snap)


func ingest_decoded_snapshot_chunk(snap: Dictionary) -> void:
	## Applies local authoritative pose + ack_seq AND any included remote updates independently,
	## ensuring losing another chunk NEVER stalls local reconciliation or input acknowledgement (Req #3).
	var s_tick := int(snap.get("server_tick", 0))
	_paused = bool(snap.get("paused", false))

	if not _has_self_snapshot or SimProtocol.is_seq_newer(s_tick, _latest_self_tick):
		_latest_self_tick = s_tick
		_has_self_snapshot = true
		var self_st: Dictionary = snap.get("self_state", {}) as Dictionary
		_latest_self_snapshot = {
			"server_tick": s_tick,
			"ack_seq": int(snap.get("ack_seq", 0)),
			"entity_id": int(self_st.get("entity_id", _local_entity_id)),
			"pos": self_st.get("pos", _initial_pos),
			"vel": self_st.get("vel", Vector3.ZERO),
			"yaw": float(self_st.get("yaw", 0.0)),
			"flags": int(self_st.get("flags", 0))
		}

	for rem_var: Variant in (snap.get("remotes", []) as Array):
		var rem: Dictionary = rem_var as Dictionary
		var rid := int(rem.get("entity_id", 0))
		if rid <= 0 or rid == _local_entity_id:
			continue
		var prev_rt := int(_remote_latest_tick.get(rid, -1))
		if prev_rt < 0 or SimProtocol.is_seq_newer(s_tick, prev_rt):
			_remote_latest_tick[rid] = s_tick
			var rem_copy := rem.duplicate()
			rem_copy["server_tick"] = s_tick
			_pending_remote_states[rid] = rem_copy
