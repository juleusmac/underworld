class_name CitySimulationNode
extends RefCounted
## Shared base controller for city simulation processes (Oakland or Chicago inside an official shard).
## Coordinates client TCP listener, Gateway registration, heartbeats, active lease safety,
## headless 30 Hz physics world, and ENet UDP movement/replication.

var _city_id: String = ""
var _controller: CityNodeController = null
var _spawn_manager: CitySpawnSessionManager = null
var _sim_world: CitySimWorld = null
var _enet_server: CityEnetServer = CityEnetServer.new()
var _sim_world_parent: Node = null
var _last_error: String = ""

var lease_renew_interval_sec: int = 15
var pose_checkpoint_interval_sec: int = 10
var gateway_outage_max_grace_sec: int = SimProtocol.GATEWAY_RECONNECT_MAX_WAIT_SEC

var _gw_outage_started_at: int = 0
var _last_lease_renew_at: int = 0
var _last_checkpoint_at: int = 0
var _snapshot_accum: float = 0.0
var _in_poll_gw: bool = false


func _init(
	p_city_id: String,
	p_shard_id: String,
	listen_host: String,
	listen_port: int,
	gateway_host: String,
	gateway_port: int,
	internal_secret: String = "",
	node_instance_id: String = "",
	heartbeat_interval_sec: int = 5
) -> void:
	_city_id = p_city_id.strip_edges()
	_controller = CityNodeController.new(
		p_shard_id,
		_city_id,
		listen_host,
		listen_port,
		gateway_host,
		gateway_port,
		internal_secret,
		node_instance_id,
		heartbeat_interval_sec
	)
	_spawn_manager = CitySpawnSessionManager.new(_controller)
	_spawn_manager.set_sim_callbacks(
		Callable(self, "_on_sim_session_revoked"),
		Callable(self, "_on_sim_session_bound"),
		Callable(self, "_on_sim_session_udp_dropped")
	)
	_sim_world = CitySimWorld.new(_city_id)


func set_pump_callback(pump: Callable) -> void:
	_controller.set_pump_callback(pump)


func get_controller() -> CityNodeController:
	return _controller


func get_spawn_manager() -> CitySpawnSessionManager:
	return _spawn_manager


func get_sim_world() -> CitySimWorld:
	return _sim_world


func get_enet_server() -> CityEnetServer:
	return _enet_server


func get_shard_id() -> String:
	return _controller.shard_id


func get_city_id() -> String:
	return _city_id


func get_last_error() -> String:
	return _last_error


func is_running() -> bool:
	return _controller.is_registered() and _spawn_manager.is_listening()


func attach_sim_world(parent_node: Node) -> void:
	if parent_node == null or _sim_world == null:
		return
	if _sim_world.get_parent() == parent_node:
		return
	if _sim_world.get_parent() != null:
		_sim_world.get_parent().remove_child(_sim_world)
	parent_node.add_child(_sim_world)
	_sim_world_parent = parent_node


func detach_sim_world() -> void:
	if _sim_world != null and is_instance_valid(_sim_world):
		if _sim_world.get_parent() != null:
			_sim_world.get_parent().remove_child(_sim_world)
	_sim_world_parent = null


func startup(now_ts: int = -1) -> Dictionary:
	_last_error = ""
	if not WorldTopology.is_valid_shard_id(_controller.shard_id):
		_last_error = "Invalid official shard_id '%s'." % _controller.shard_id
		return {"ok": false, "code": "ERR_INVALID_SHARD", "error": _last_error}
	if not WorldTopology.is_valid_city_id(_city_id):
		_last_error = "Invalid city_id '%s'." % _city_id
		return {"ok": false, "code": "ERR_INVALID_CITY", "error": _last_error}

	var listen_res := _spawn_manager.start_client_listener()
	if not listen_res.get("ok", false):
		_last_error = String(listen_res.get("error", "Failed binding %s client listener." % _city_id))
		return listen_res

	var udp_port := _controller.sim_listen_port if _controller.sim_listen_port > 0 else CityConfig.derive_sim_port(_controller.listen_port)
	var enet_res := _enet_server.start(_controller.listen_host, udp_port, WorldTopology.DEFAULT_SHARD_PLAYER_CAP + 32)
	if not enet_res.get("ok", false):
		_spawn_manager.stop_client_listener()
		_last_error = String(enet_res.get("error", "Failed binding %s ENet UDP port." % _city_id))
		return enet_res

	var reg_res := _controller.connect_and_register(now_ts)
	if not reg_res.get("ok", false):
		_enet_server.stop()
		_spawn_manager.stop_client_listener()
		_last_error = String(reg_res.get("error", "%s registration with Gateway failed." % _city_id))
		return reg_res

	var ts := now_ts if now_ts >= 0 else int(Time.get_unix_time_from_system())
	_gw_outage_started_at = 0
	_last_lease_renew_at = ts
	_last_checkpoint_at = ts
	if _sim_world != null:
		_sim_world.set_simulation_paused(false)

	return {
		"ok": true,
		"shard_id": _controller.shard_id,
		"city_id": _city_id,
		"listen_host": _controller.listen_host,
		"listen_port": _controller.listen_port,
		"sim_udp_port": udp_port,
		"registration": reg_res
	}


func reconnect(gateway_port_override: int = -1, now_ts: int = -1) -> Dictionary:
	_last_error = ""
	if gateway_port_override > 0:
		_controller.gateway_port = gateway_port_override
	if not _spawn_manager.is_listening():
		var listen_res := _spawn_manager.start_client_listener()
		if not listen_res.get("ok", false):
			_last_error = String(listen_res.get("error", "Failed binding %s client listener." % _city_id))
			return listen_res
	if not _enet_server.is_listening():
		var udp_port := _controller.sim_listen_port if _controller.sim_listen_port > 0 else CityConfig.derive_sim_port(_controller.listen_port)
		var enet_res := _enet_server.start(_controller.listen_host, udp_port, WorldTopology.DEFAULT_SHARD_PLAYER_CAP + 32)
		if not enet_res.get("ok", false):
			_last_error = String(enet_res.get("error", "Failed binding %s ENet UDP listener." % _city_id))
			return enet_res
	var rec_res := _controller.reconnect(now_ts)
	if not rec_res.get("ok", false):
		_last_error = String(rec_res.get("error", "%s reconnect failed." % _city_id))
		return rec_res

	var ts := now_ts if now_ts >= 0 else int(Time.get_unix_time_from_system())
	_reconcile_recovered_leases(ts)
	return rec_res


func step_physics_tick(delta: float, now_ms: int = -1, now_ts: int = -1) -> void:
	if _sim_world == null or not _sim_world.is_inside_tree():
		return
	var ts := now_ts if now_ts >= 0 else int(Time.get_unix_time_from_system())
	if _enet_server.is_listening():
		_enet_server.poll_network(_spawn_manager, _sim_world, now_ms, ts)

	var reconnecting_eids := _collect_udp_reconnecting_entities()
	var step_out := _sim_world.step_simulation(delta, reconnecting_eids, now_ms)
	var positions: Dictionary = step_out.get("positions", {}) as Dictionary
	for char_var: Variant in positions.keys():
		_spawn_manager.set_active_player_position(int(char_var), positions[char_var] as Vector3)

	_snapshot_accum += delta
	var snap_interval := 1.0 / float(SimProtocol.SNAPSHOT_HZ)
	if _snapshot_accum >= snap_interval:
		while _snapshot_accum >= snap_interval:
			_snapshot_accum -= snap_interval
		if _enet_server.is_listening():
			_enet_server.broadcast_tick_updates(_sim_world)


func _collect_udp_reconnecting_entities() -> Dictionary:
	var out: Dictionary = {}
	for cid: int in _spawn_manager.get_active_character_ids():
		var rec := _spawn_manager.get_active_player_record(cid)
		if String(rec.get("sim_state", "")) == "UDP_RECONNECTING":
			var eid := int(rec.get("entity_id", 0))
			if eid > 0:
				out[eid] = true
	return out


func _set_simulation_paused(paused: bool, code: String = "", reason: String = "") -> void:
	if _sim_world == null:
		return
	if _sim_world.is_simulation_paused() == paused:
		return
	_sim_world.set_simulation_paused(paused)
	_enet_server.broadcast_sim_status("paused_gateway_sync" if paused else "active", code, reason)


func _reconcile_recovered_leases(now_ts: int) -> void:
	## Verifies every held active player lease directly against Gateway after reconnect before resuming simulation.
	for cid: int in _spawn_manager.get_active_character_ids():
		var rec := _spawn_manager.get_active_player_record(cid)
		if rec.is_empty():
			continue
		var lease_id := String(rec.get("lease_id", ""))
		var ren := _controller.renew_player_lease(lease_id)
		if not ren.get("ok", false):
			_spawn_manager.schedule_tcp_disconnect(String(rec.get("peer_id", "")))
			_spawn_manager.leave_character(cid, false)
			continue
		var new_exp := int((ren.get("data", {}) as Dictionary).get("expires_at", 0))
		if new_exp > 0:
			_spawn_manager.update_character_lease_expiry(cid, new_exp)
		var pos: Vector3 = rec.get("last_position", CitySpawnContract.get_default_spawn_position(_city_id))
		_controller.commit_player_state(cid, lease_id, CitySpawnContract.build_pose_checkpoint_patch(pos))

	_gw_outage_started_at = 0
	_last_lease_renew_at = now_ts
	_last_checkpoint_at = now_ts
	_set_simulation_paused(false, "ERR_NONE", "Gateway connection restored.")


func poll(now_ts: int = -1) -> Dictionary:
	var ts := now_ts if now_ts >= 0 else int(Time.get_unix_time_from_system())
	var client_msgs := _spawn_manager.poll_clients()
	var enet_events := 0
	if _enet_server.is_listening():
		enet_events = _enet_server.poll_network(_spawn_manager, _sim_world, -1, ts)

	_spawn_manager.sweep_sim_grace_timeouts(ts)

	var gw_ok := _controller.is_registered()
	var hb_res: Dictionary = {"ok": gw_ok}
	if not _in_poll_gw:
		_in_poll_gw = true
		hb_res = _controller.tick(_spawn_manager.get_active_player_count(), ts)
		gw_ok = hb_res.get("ok", false) and _controller.is_registered()
		if not gw_ok:
			handle_gateway_unavailable(ts)
		else:
			if _gw_outage_started_at > 0:
				_reconcile_recovered_leases(ts)
			else:
				_maintain_active_leases_and_checkpoints(ts)
		_in_poll_gw = false

	return {
		"ok": gw_ok,
		"client_messages_handled": client_msgs,
		"enet_events_handled": enet_events,
		"active_players": _spawn_manager.get_active_player_count(),
		"sim_paused": _sim_world.is_simulation_paused() if _sim_world != null else false,
		"heartbeat": hb_res
	}


func handle_gateway_unavailable(now_ts: int = -1) -> void:
	## Bounded Gateway outage handling: pauses simulation immediately, respects exact Gateway expires_at,
	## and evicts all unconfirmed sessions fail-closed once outage grace elapses.
	var ts := now_ts if now_ts >= 0 else int(Time.get_unix_time_from_system())
	if _gw_outage_started_at == 0:
		_gw_outage_started_at = ts
	_set_simulation_paused(true, "ERR_GATEWAY_UNREACHABLE", "Gateway unreachable; simulation paused.")

	if ts - _gw_outage_started_at >= gateway_outage_max_grace_sec:
		_spawn_manager.despawn_all_and_release(false)
		return

	# Never simulate past Gateway-authoritative lease expiration while Gateway is offline.
	for cid: int in _spawn_manager.get_active_character_ids():
		var rec := _spawn_manager.get_active_player_record(cid)
		var exp_at := int(rec.get("expires_at", 0))
		if exp_at > 0 and ts >= exp_at:
			_spawn_manager.schedule_tcp_disconnect(String(rec.get("peer_id", "")))
			_spawn_manager.leave_character(cid, false)


func _maintain_active_leases_and_checkpoints(now_ts: int) -> void:
	var cids := _spawn_manager.get_active_character_ids()
	if cids.is_empty():
		_last_lease_renew_at = now_ts
		_last_checkpoint_at = now_ts
		return

	if now_ts - _last_lease_renew_at >= maxi(1, lease_renew_interval_sec):
		_last_lease_renew_at = now_ts
		for cid: int in cids:
			var rec := _spawn_manager.get_active_player_record(cid)
			if rec.is_empty():
				continue
			var lease_id := String(rec.get("lease_id", ""))
			var ren := _controller.renew_player_lease(lease_id)
			if not ren.get("ok", false):
				_spawn_manager.schedule_tcp_disconnect(String(rec.get("peer_id", "")))
				_spawn_manager.leave_character(cid, false)
			else:
				var new_exp := int((ren.get("data", {}) as Dictionary).get("expires_at", 0))
				if new_exp > 0:
					_spawn_manager.update_character_lease_expiry(cid, new_exp)

	if now_ts - _last_checkpoint_at >= maxi(1, pose_checkpoint_interval_sec):
		_last_checkpoint_at = now_ts
		for cid: int in _spawn_manager.get_active_character_ids():
			var rec := _spawn_manager.get_active_player_record(cid)
			if rec.is_empty():
				continue
			var lease_id := String(rec.get("lease_id", ""))
			var pos: Vector3 = rec.get("last_position", CitySpawnContract.get_default_spawn_position(_city_id))
			_controller.commit_player_state(cid, lease_id, CitySpawnContract.build_pose_checkpoint_patch(pos))


func _on_sim_session_revoked(_character_id: int, entity_id: int, _enet_peer_id: int, reason: String) -> void:
	if entity_id > 0:
		_enet_server.disconnect_entity_peer(entity_id, "ERR_SESSION_ENDED", reason)
		if _sim_world != null:
			_sim_world.despawn_actor(entity_id)


func _on_sim_session_bound(_character_id: int, entity_id: int, _enet_peer_id: int, display_name: String, pos: Vector3, yaw: float) -> void:
	if _sim_world != null and entity_id > 0 and not _sim_world.has_actor(entity_id):
		_sim_world.spawn_actor(entity_id, _character_id, display_name, pos, yaw)


func _on_sim_session_udp_dropped(_character_id: int, _entity_id: int, _old_peer_id: int) -> void:
	pass


func shutdown(reason: String = "shutdown") -> Dictionary:
	_spawn_manager.set_post_claim_test_hook(Callable())
	_spawn_manager.despawn_all_and_release(_gw_outage_started_at == 0)
	_enet_server.stop()
	if _sim_world != null and is_instance_valid(_sim_world):
		_sim_world.clear_all_actors()
		detach_sim_world()
		_sim_world.free()
		_sim_world = null
	_spawn_manager.stop_client_listener()
	return _controller.shutdown(reason)
