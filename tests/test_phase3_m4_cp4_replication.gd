extends SceneTree
## Phase 3 Milestone 4 — CP4 Verification:
## Prediction alignment, soft replay reconciliation, hard server-wins snap,
## independent snapshot chunk loss resilience (Requirement #3), and RemotePlayerProxy interpolation.

var _failures: Array[String] = []


func _init() -> void:
	call_deferred("_run")


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)
		printerr("FAIL: %s" % msg)


func _run() -> void:
	print("=== Phase 3 Milestone 4 CP4: Movement Prediction, Reconciliation & Chunk Loss Test ===")

	# 1. Requirement #3: Dropping chunk_0 MUST NOT lose local self_state or ack_seq when chunk_1 arrives!
	var sim_cli := CitySimEnetClient.new()
	var self_st := {
		"entity_id": 155555,
		"pos": Vector3(6.4, 0.18, -8.0),
		"vel": Vector3(4.4, 0.0, 0.0),
		"yaw": -1.57,
		"flags": SimProtocol.STATE_GROUNDED
	}
	var remotes: Array = []
	for i: int in range(40):
		remotes.append({
			"entity_id": 250000 + i,
			"pos": Vector3(float(i), 0.18, 2.0),
			"vel": Vector3.ZERO,
			"yaw": 0.0,
			"flags": SimProtocol.STATE_GROUNDED
		})
	var chunks := SimProtocol.build_snapshot_chunks(120, 77, false, self_st, remotes)
	_assert(chunks.size() == 2, "40 remotes must emit 2 chunks")
	# Simulate complete loss of chunk_0; ingest ONLY chunk_1!
	var dec_c1 := SimProtocol.decode_snapshot_chunk(chunks[1])
	_assert(dec_c1.get("ok", false), "Chunk 1 decode failed")
	sim_cli.ingest_decoded_snapshot_chunk(dec_c1)
	_assert(sim_cli.has_self_snapshot(), "Chunk 1 alone must establish local authoritative snapshot immediately")
	var snap_applied := sim_cli.get_latest_self_snapshot()
	_assert(int(snap_applied.get("ack_seq", 0)) == 77, "Chunk 1 alone must protect ack_seq (expected 77)")
	_assert((snap_applied.get("pos", Vector3.ZERO) as Vector3).distance_to(Vector3(6.4, 0.18, -8.0)) < 0.01, "Chunk 1 alone must protect local pose")
	var rem_out := sim_cli.pop_remote_updates()
	_assert(rem_out.size() == 8, "Chunk 1 must apply its 8 remote players independently without waiting for Chunk 0 (got %d)" % rem_out.size())

	# 2. Client prediction, soft replay reconciliation, and hard server-wins snap
	var col_packed := load("res://scenes/world/oakland/oakland_block_collision.tscn") as PackedScene
	var col_shell := col_packed.instantiate() as Node3D
	var p_packed := load("res://scenes/player/player.tscn") as PackedScene
	var player := p_packed.instantiate() as PlayerController
	root.add_child(col_shell)
	root.add_child(player)
	player.teleport_to_spawn(OaklandBlockSpec.DEFAULT_SPAWN_POS, 0.0)
	player.bind_online_sim(sim_cli)
	await physics_frame

	# Build a few predicted commands on client
	Input.action_press("move_forward")
	for _i: int in range(16):
		await physics_frame
	Input.action_release("move_forward")
	_assert(player.get_prediction_history_size() >= 4, "Predicted movement should buffer commands in history")

	# Apply moderate divergence (0.35m offset from predicted position) -> soft replay & visual damping
	var cur_pos := player.global_position
	var ack_target := 2
	player.apply_authoritative_snapshot({
		"server_tick": 125,
		"ack_seq": ack_target,
		"pos": Vector3(cur_pos.x + 0.35, cur_pos.y, cur_pos.z + 0.35),
		"vel": player.velocity,
		"flags": SimProtocol.STATE_GROUNDED
	})
	_assert(player.get_reconcile_snap_count() == 0, "Moderate drift <= 1.50m must reconcile without hard snap")
	_assert(player.get_last_reconcile_error_m() > 0.1, "Reconcile error distance must be recorded")

	# Inject severe tampered/diverged client offset (> 1.50m) -> server MUST win via hard snap!
	player.global_position += Vector3(5.0, 0.0, 0.0)
	var auth_target := Vector3(1.0, 0.0, -2.0)
	player.apply_authoritative_snapshot({
		"server_tick": 130,
		"ack_seq": 999999,
		"pos": auth_target,
		"vel": Vector3.ZERO,
		"flags": SimProtocol.STATE_GROUNDED
	})
	_assert(player.get_reconcile_snap_count() == 1, "Large error > 1.50m must hard-snap to server")
	_assert(player.global_position.distance_to(auth_target) < 0.05, "Server always wins on large prediction divergence (pos=%s)" % [player.global_position])

	# 2b. Regression: ack_seq older than _pred_history[0] with full 64-entry ring overflow -> MUST snap & clear!
	var snap_before_overflow := player.get_reconcile_snap_count()
	var auth_overflow := Vector3(-6.28, 0.0, 0.0)
	player.global_position = Vector3(-11.93, 0.0, 0.0)
	player._pred_history.clear()
	for s_ov: int in range(37, 101):
		player._pred_history.append({
			"seq": s_ov,
			"move_axes": Vector2(-1.0, 0.0),
			"cam_yaw": 0.0,
			"sprint": false,
			"jump": false,
			"prev_jump_held": false,
			"post_pos": Vector3(-0.12 * float(s_ov), 0.0, 0.0),
			"post_vel": Vector3(-4.5, 0.0, 0.0)
		})
	player.apply_authoritative_snapshot({
		"server_tick": 140,
		"ack_seq": 30,
		"pos": auth_overflow,
		"vel": Vector3.ZERO,
		"flags": SimProtocol.STATE_GROUNDED
	})
	_assert(player.global_position.distance_to(auth_overflow) < 0.05, "Ring-overflow stale ack must reconcile to server_pos (pos=%s)" % [player.global_position])
	_assert(player.get_prediction_history_size() == 0, "Ring-overflow stale ack must clear stale _pred_history")
	_assert(player.get_reconcile_snap_count() == snap_before_overflow + 1, "Ring-overflow stale ack must trigger controlled snap fallback")

	# 2c. Regression: ack_seq older than _pred_history[0] with 6 idle entries (moderate drift -> replay, severe drift -> snap)
	var snap_before_idle := player.get_reconcile_snap_count()
	var auth_idle := Vector3(-6.28, 0.0, 0.0)
	player.global_position = Vector3(-6.88, 0.0, 0.0) # 0.60m moderate drift <= 1.50m
	player._pred_history.clear()
	for s_id: int in range(36, 42):
		player._pred_history.append({
			"seq": s_id,
			"move_axes": Vector2.ZERO,
			"cam_yaw": 0.0,
			"sprint": false,
			"jump": false,
			"prev_jump_held": false,
			"post_pos": Vector3(-6.88, 0.0, 0.0),
			"post_vel": Vector3.ZERO
		})
	player.apply_authoritative_snapshot({
		"server_tick": 145,
		"ack_seq": 35,
		"pos": auth_idle,
		"vel": Vector3.ZERO,
		"flags": SimProtocol.STATE_GROUNDED
	})
	_assert(player.global_position.distance_to(auth_idle) < 0.05, "6-entry idle history with moderate drift must reconcile to server_pos via replay (pos=%s)" % [player.global_position])
	_assert(player.get_reconcile_snap_count() == snap_before_idle, "6-entry idle history with moderate drift (0.60m) must replay without hard snap")

	player.global_position = Vector3(-11.93, 0.0, 0.0) # 5.65m severe drift > 1.50m
	player.apply_authoritative_snapshot({
		"server_tick": 150,
		"ack_seq": 35,
		"pos": auth_idle,
		"vel": Vector3.ZERO,
		"flags": SimProtocol.STATE_GROUNDED
	})
	_assert(player.global_position.distance_to(auth_idle) < 0.05, "6-entry idle history with severe drift (5.65m) must snap to server_pos (pos=%s)" % [player.global_position])
	_assert(player.get_reconcile_snap_count() == snap_before_idle + 1, "6-entry idle history with severe drift must hard-snap cleanly")

	# 2d. Regression: valid unacknowledged moving inputs preserved & replayed when ack_idx == -1 and drift <= 1.50m
	var snap_before_replay := player.get_reconcile_snap_count()
	var auth_move := Vector3(-2.0, 0.0, 0.0)
	player.global_position = Vector3(-2.35, 0.0, 0.0)
	player._pred_history.clear()
	for s_mv: int in range(51, 54):
		player._pred_history.append({
			"seq": s_mv,
			"move_axes": Vector2(-1.0, 0.0),
			"cam_yaw": 0.0,
			"sprint": false,
			"jump": false,
			"prev_jump_held": false,
			"post_pos": Vector3(-2.35, 0.0, 0.0),
			"post_vel": Vector3(-4.5, 0.0, 0.0)
		})
	player.apply_authoritative_snapshot({
		"server_tick": 155,
		"ack_seq": 50,
		"pos": auth_move,
		"vel": Vector3(-4.5, 0.0, 0.0),
		"flags": SimProtocol.STATE_GROUNDED
	})
	_assert(player.get_reconcile_snap_count() == snap_before_replay, "Valid unacked moving inputs within snap threshold must replay without hard snap")
	_assert(player.get_prediction_history_size() == 3, "Valid unacked moving inputs must remain preserved in _pred_history")
	_assert(player.global_position.x < auth_move.x - 0.1, "Replaying valid unacked westward inputs must advance past server_pos (pos=%s)" % [player.global_position])

	# 3. RemotePlayerProxy interpolation & visual locomotion
	var proxy := RemotePlayerProxy.new()
	proxy.setup(404040, "OaklandPartner", Vector3(0.0, 0.0, 0.0), 0.0)
	root.add_child(proxy)
	var base_ms := Time.get_ticks_msec()
	proxy.push_snapshot({"server_tick": 10, "pos": Vector3(2.0, 0.0, 0.0), "vel": Vector3(4.4, 0.0, 0.0), "yaw": -1.57, "flags": SimProtocol.STATE_GROUNDED}, base_ms)
	proxy.push_snapshot({"server_tick": 12, "pos": Vector3(4.0, 0.0, 0.0), "vel": Vector3(4.4, 0.0, 0.0), "yaw": -1.57, "flags": SimProtocol.STATE_GROUNDED | SimProtocol.STATE_SPRINTING}, base_ms + 80)
	for _p: int in range(12):
		await process_frame
	_assert(proxy.position.x > 0.25 and proxy.position.x <= 4.1, "RemotePlayerProxy must smoothly interpolate toward latest replicated target (x=%.2f)" % proxy.position.x)

	proxy.get_parent().remove_child(proxy)
	proxy.free()
	player.get_parent().remove_child(player)
	player.free()
	col_shell.get_parent().remove_child(col_shell)
	col_shell.free()
	sim_cli.disconnect_sim()
	await process_frame

	if _failures.is_empty():
		print("PASS: Phase 3 Milestone 4 CP4 Prediction, Reconciliation & Chunk Resilience passed!")
		quit(0)
	else:
		printerr("FAIL COUNT: %d" % _failures.size())
		quit(1)
