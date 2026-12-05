class_name CitySimWorld
extends SubViewport
## Server-authoritative headless 3D physics world for Oakland (and extensible city collision).
## Uses shared oakland_block_collision.tscn + PlayerKinematics with zero rendering overhead.

const OAKLAND_COLLISION_SCENE_PATH := "res://scenes/world/oakland/oakland_block_collision.tscn"

var _city_id: String = "oakland"
var _collision_root: Node3D = null
var _actors_root: Node3D = null
var _actors: Dictionary = {} # entity_id (int) -> Dictionary
var _aoi_grid: CityAoiGrid = CityAoiGrid.new()
var _server_tick: int = 0
var _simulation_paused: bool = false

# Phase 4 M2 streamed road-network collision subsystems (Oakland)
var _road_network: OaklandRoadNetwork = null
var _collision_builder: OaklandRoadCollisionBuilder = null
var _road_streamer: OaklandRoadStreamer = null
var _chunk_nodes: Dictionary = {} # key "bx,bz" -> Node3D
var _chunk_node_pool: Dictionary = {} # key "bx,bz" -> detached reusable Node3D
var _walkable_bounds_min: Vector3 = OaklandBlockSpec.PLAYER_WORLD_BOUNDS_MIN
var _walkable_bounds_max: Vector3 = OaklandBlockSpec.PLAYER_WORLD_BOUNDS_MAX
var _last_stream_usec: int = 0
var _last_physics_usec: int = 0
var _last_aoi_usec: int = 0
var _last_step_total_usec: int = 0


func _init(p_city_id: String = "oakland") -> void:
	_city_id = p_city_id.strip_edges()
	own_world_3d = true
	physics_object_picking = false
	render_target_update_mode = SubViewport.UPDATE_DISABLED
	size = Vector2i(16, 16)
	name = "CitySimWorld_%s" % _city_id

	_actors_root = Node3D.new()
	_actors_root.name = "SimActors"
	add_child(_actors_root)

	_mount_city_collision()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		for node_var: Variant in _chunk_node_pool.values():
			var node := node_var as Node3D
			if node != null and is_instance_valid(node):
				node.free()
		_chunk_node_pool.clear()


func _mount_city_collision() -> void:
	if _city_id == "oakland":
		var net := OaklandRoadNetwork.load_default()
		if net.is_loaded():
			_road_network = net
			_collision_builder = OaklandRoadCollisionBuilder.new(_road_network)
			_road_streamer = OaklandRoadStreamer.new(_road_network, 1, true)
			var wb := _road_network.get_walkable_world_bounds()
			_walkable_bounds_min = wb["min"] as Vector3
			_walkable_bounds_max = wb["max"] as Vector3
			_collision_root = Node3D.new()
			_collision_root.name = "OaklandRoadCollisionRoot"
			add_child(_collision_root)
			_sync_collision_chunks()
			return
		var packed := load(OAKLAND_COLLISION_SCENE_PATH) as PackedScene
		if packed != null:
			_collision_root = packed.instantiate() as Node3D
	if _collision_root == null:
		# Clean minimal static foundation fallback for cities whose 3D block isn't constructed yet (e.g. Chicago).
		var sb := StaticBody3D.new()
		sb.name = "DefaultFlatFoundation"
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(120.0, 1.0, 120.0)
		cs.shape = box
		cs.position = Vector3(0.0, -0.5, 0.0)
		sb.add_child(cs)
		var root_node := Node3D.new()
		root_node.name = "FallbackCollisionShell"
		root_node.add_child(sb)
		_collision_root = root_node
	add_child(_collision_root)


func get_aoi_grid() -> CityAoiGrid:
	return _aoi_grid


func get_road_network() -> OaklandRoadNetwork:
	return _road_network


func get_road_streamer() -> OaklandRoadStreamer:
	return _road_streamer


func get_active_block_count() -> int:
	return _chunk_nodes.size()


func get_performance_stats() -> Dictionary:
	return {
		"actor_count": _actors.size(),
		"active_block_count": _chunk_nodes.size(),
		"cached_chunk_count": _collision_builder.get_cached_chunk_count() if _collision_builder != null else 0,
		"last_stream_usec": _last_stream_usec,
		"last_physics_usec": _last_physics_usec,
		"last_aoi_usec": _last_aoi_usec,
		"last_step_total_usec": _last_step_total_usec
	}


func _sync_collision_chunks() -> void:
	if _road_streamer == null or _collision_builder == null or _collision_root == null:
		_last_stream_usec = 0
		return
	var t0 := Time.get_ticks_usec()
	var positions: Array[Vector3] = []
	for eid_var: Variant in _actors.keys():
		var body := (_actors[eid_var] as Dictionary)["body"] as CharacterBody3D
		positions.append(body.global_position if body.is_inside_tree() else body.position)
	var diff := _road_streamer.update_active_positions(positions)
	if bool(diff.get("changed", false)):
		for rm_bc: Vector2i in (diff["removed"] as Array):
			var rk := OaklandRoadNetwork.block_key(rm_bc)
			if _chunk_nodes.has(rk):
				var node := _chunk_nodes[rk] as Node3D
				_chunk_nodes.erase(rk)
				if node != null and is_instance_valid(node):
					if node.get_parent() != null:
						node.get_parent().remove_child(node)
					_chunk_node_pool[rk] = node
		for add_bc: Vector2i in (diff["added"] as Array):
			var ak := OaklandRoadNetwork.block_key(add_bc)
			if not _chunk_nodes.has(ak):
				var chunk_node: Node3D = null
				if _chunk_node_pool.has(ak):
					chunk_node = _chunk_node_pool[ak] as Node3D
					_chunk_node_pool.erase(ak)
				if chunk_node == null or not is_instance_valid(chunk_node):
					chunk_node = _collision_builder.build_block_collision_node(add_bc, true)
				_collision_root.add_child(chunk_node)
				_chunk_nodes[ak] = chunk_node
	_last_stream_usec = Time.get_ticks_usec() - t0


func get_server_tick() -> int:
	return _server_tick


func is_simulation_paused() -> bool:
	return _simulation_paused


func set_simulation_paused(paused: bool) -> void:
	_simulation_paused = paused


func has_actor(entity_id: int) -> bool:
	return _actors.has(entity_id)


func get_actor_count() -> int:
	return _actors.size()


func get_actor_ids() -> Array[int]:
	var out: Array[int] = []
	for k: Variant in _actors.keys():
		out.append(int(k))
	return out


func spawn_actor(
	entity_id: int,
	character_id: int,
	display_name: String,
	pos: Vector3,
	yaw: float = 0.0,
	now_ms: int = -1
) -> Dictionary:
	if entity_id <= 0:
		return {"ok": false, "code": "ERR_INVALID_ENTITY"}
	if _actors.has(entity_id):
		despawn_actor(entity_id)

	var ms := now_ms if now_ms >= 0 else Time.get_ticks_msec()
	var body := CharacterBody3D.new()
	body.name = "SimActor_%d" % entity_id
	var col := CollisionShape3D.new()
	col.name = "CollisionShape3D"
	var cap := CapsuleShape3D.new()
	cap.radius = PlayerMovementSpec.CAPSULE_RADIUS
	cap.height = PlayerMovementSpec.CAPSULE_HEIGHT
	col.shape = cap
	col.position = Vector3(0.0, PlayerMovementSpec.CAPSULE_HEIGHT * 0.5, 0.0)
	body.add_child(col)

	PlayerKinematics.configure_body(body)
	body.position = pos
	_actors_root.add_child(body)

	_actors[entity_id] = {
		"entity_id": entity_id,
		"character_id": character_id,
		"name": display_name,
		"body": body,
		"kin_state": PlayerKinematics.new_state(yaw),
		"input_queue": [],
		"has_received_seq": false,
		"last_received_seq": 0,
		"last_processed_seq": 0,
		"last_valid_input_ms": ms,
		"coast_ticks": 0,
		"rate_win_start_ms": ms,
		"rate_count": 0,
		"last_move": Vector2.ZERO,
		"last_yaw": yaw,
		"last_sprint": false,
		"last_jump": false
	}
	_sync_collision_chunks()
	_rebuild_aoi_grid()
	return {"ok": true, "entity_id": entity_id}


func despawn_actor(entity_id: int) -> void:
	if not _actors.has(entity_id):
		return
	var actor: Dictionary = _actors[entity_id]
	var body := actor.get("body") as CharacterBody3D
	_actors.erase(entity_id)
	if body != null and is_instance_valid(body):
		if body.get_parent() != null:
			body.get_parent().remove_child(body)
		body.free()
	_sync_collision_chunks()
	_rebuild_aoi_grid()


func clear_all_actors() -> void:
	for eid: int in get_actor_ids():
		despawn_actor(eid)


func queue_input(entity_id: int, cmd: Dictionary, now_ms: int = -1) -> Dictionary:
	if not _actors.has(entity_id):
		return {"ok": false, "code": "ERR_ENTITY_NOT_FOUND"}
	var ms := now_ms if now_ms >= 0 else Time.get_ticks_msec()
	var actor: Dictionary = _actors[entity_id]

	# Per-second flood and rate enforcement
	if ms - int(actor["rate_win_start_ms"]) >= 1000:
		actor["rate_win_start_ms"] = ms
		actor["rate_count"] = 0
	var rc := int(actor["rate_count"]) + 1
	actor["rate_count"] = rc
	if rc > SimProtocol.INPUT_FLOOD_KICK_PER_SEC:
		return {"ok": false, "kick": true, "code": "ERR_INPUT_FLOOD", "error": "Input packet flood exceeded limit."}
	if rc > SimProtocol.INPUT_RATE_LIMIT_PER_SEC:
		return {"ok": false, "kick": false, "code": "ERR_RATE_LIMITED", "error": "Input rate capped."}

	var seq := int(cmd.get("seq", 0))
	if bool(actor["has_received_seq"]):
		var prev_rx := int(actor["last_received_seq"])
		if not SimProtocol.is_seq_newer(seq, prev_rx):
			return {"ok": false, "kick": false, "code": "ERR_STALE_SEQ", "error": "Out-of-order or duplicate input seq."}
		var last_proc := int(actor["last_processed_seq"])
		if SimProtocol.seq_distance(seq, last_proc) > SimProtocol.MAX_SEQ_JUMP:
			return {"ok": false, "kick": false, "code": "ERR_SEQ_JUMP", "error": "Input sequence jump too large."}

	var queue: Array = actor["input_queue"]
	if queue.size() >= SimProtocol.MAX_QUEUED_INPUTS:
		return {"ok": false, "kick": false, "code": "ERR_QUEUE_FULL", "error": "Input command queue full."}

	actor["has_received_seq"] = true
	actor["last_received_seq"] = seq
	queue.append({
		"seq": seq,
		"move_axes": cmd.get("move_axes", Vector2.ZERO),
		"cam_yaw": float(cmd.get("cam_yaw", 0.0)),
		"buttons": int(cmd.get("buttons", 0)),
		"rx_ms": ms
	})
	return {"ok": true}


func step_simulation(delta: float, udp_reconnecting_entities: Dictionary = {}, now_ms: int = -1) -> Dictionary:
	var step_t0 := Time.get_ticks_usec()
	_server_tick += 1
	var ms := now_ms if now_ms >= 0 else Time.get_ticks_msec()
	var step_dt := clampf(delta, 0.005, SimProtocol.SIM_TICK_DT * 1.15)
	_sync_collision_chunks()
	var phys_t0 := Time.get_ticks_usec()
	var kin_cfg := PlayerKinematics.default_config()
	kin_cfg["enforce_block_bounds"] = (_city_id == "oakland")
	kin_cfg["bounds_min"] = _walkable_bounds_min
	kin_cfg["bounds_max"] = _walkable_bounds_max

	var updated_positions: Dictionary = {} # character_id (int) -> Vector3

	for eid_var: Variant in _actors.keys():
		var eid := int(eid_var)
		var actor: Dictionary = _actors[eid]
		var body := actor["body"] as CharacterBody3D
		var kin_state: Dictionary = actor["kin_state"]
		var queue: Array = actor["input_queue"]

		if _simulation_paused:
			body.velocity = Vector3.ZERO
			queue.clear()
			actor["last_received_seq"] = int(actor["last_processed_seq"])
			updated_positions[int(actor["character_id"])] = body.global_position
			continue

		if udp_reconnecting_entities.has(eid):
			queue.clear()
			actor["last_received_seq"] = int(actor["last_processed_seq"])
			PlayerKinematics.step_body(body, kin_state, Vector2.ZERO, float(actor["last_yaw"]), false, false, step_dt, kin_cfg)
			updated_positions[int(actor["character_id"])] = body.global_position
			continue

		var move_axes := Vector2.ZERO
		var cam_yaw := float(actor["last_yaw"])
		var sprint_held := false
		var jump_held := false

		if not queue.is_empty():
			var cmd: Dictionary = queue.pop_front() as Dictionary
			move_axes = cmd["move_axes"] as Vector2
			cam_yaw = float(cmd["cam_yaw"])
			var btns := int(cmd["buttons"])
			sprint_held = (btns & SimProtocol.BTN_SPRINT) != 0
			jump_held = (btns & SimProtocol.BTN_JUMP) != 0

			actor["last_processed_seq"] = int(cmd["seq"])
			actor["last_valid_input_ms"] = ms
			actor["coast_ticks"] = 0
			actor["last_move"] = move_axes
			actor["last_yaw"] = cam_yaw
			actor["last_sprint"] = sprint_held
			actor["last_jump"] = jump_held
		else:
			# Allow at most 1 frame of horizontal coasting if within neutral timeout; never synthesize jump
			var age_ms := ms - int(actor["last_valid_input_ms"])
			var coasted := int(actor["coast_ticks"])
			if age_ms <= SimProtocol.NEUTRAL_INPUT_TIMEOUT_MS and coasted < 1:
				move_axes = actor["last_move"] as Vector2
				sprint_held = bool(actor["last_sprint"])
				actor["coast_ticks"] = coasted + 1
			else:
				actor["last_move"] = Vector2.ZERO
				actor["last_sprint"] = false
				actor["last_jump"] = false

		PlayerKinematics.step_body(body, kin_state, move_axes, cam_yaw, sprint_held, jump_held, step_dt, kin_cfg)
		updated_positions[int(actor["character_id"])] = body.global_position

	_last_physics_usec = Time.get_ticks_usec() - phys_t0
	var aoi_t0 := Time.get_ticks_usec()
	_rebuild_aoi_grid()
	_last_aoi_usec = Time.get_ticks_usec() - aoi_t0
	_last_step_total_usec = Time.get_ticks_usec() - step_t0
	return {
		"tick": _server_tick,
		"positions": updated_positions
	}


func _rebuild_aoi_grid() -> void:
	var pos_map: Dictionary = {}
	for eid_var: Variant in _actors.keys():
		var eid := int(eid_var)
		var body := (_actors[eid] as Dictionary)["body"] as CharacterBody3D
		pos_map[eid] = body.global_position if body.is_inside_tree() else body.position
	_aoi_grid.rebuild(pos_map)


func get_entity_snapshot_state(entity_id: int) -> Dictionary:
	if not _actors.has(entity_id):
		return {}
	var actor: Dictionary = _actors[entity_id]
	var body := actor["body"] as CharacterBody3D
	var kin_state: Dictionary = actor["kin_state"]
	var pos := body.global_position if body.is_inside_tree() else body.position
	var on_floor := body.is_on_floor()
	var flags := 0
	if on_floor:
		flags |= SimProtocol.STATE_GROUNDED
	else:
		flags |= SimProtocol.STATE_AIRBORNE
	if bool(kin_state.get("is_sprinting", false)):
		flags |= SimProtocol.STATE_SPRINTING
	return {
		"entity_id": entity_id,
		"name": String(actor["name"]),
		"pos": pos,
		"pos_x": pos.x,
		"pos_y": pos.y,
		"pos_z": pos.z,
		"vel": body.velocity,
		"yaw": float(kin_state.get("facing_yaw", 0.0)),
		"flags": flags,
		"ack_seq": int(actor["last_processed_seq"])
	}
