class_name PlayerController
extends CharacterBody3D
## Reusable third-person CharacterBody3D controller for 1929 GAME ST. — THE UNDERWORLD.
## Handles camera-relative locomotion, sprinting, jumping, gravity, accel/decel,
## visual-facing rotation, curb/step climbing, slope stability, and Oakland collision.

@export_group("Locomotion")
@export var walk_speed: float = PlayerMovementSpec.WALK_SPEED
@export var sprint_speed: float = PlayerMovementSpec.SPRINT_SPEED
@export var jump_velocity: float = PlayerMovementSpec.JUMP_VELOCITY
@export var gravity: float = PlayerMovementSpec.GRAVITY
@export var coyote_time_s: float = PlayerMovementSpec.COYOTE_TIME_S
@export var ground_acceleration: float = PlayerMovementSpec.GROUND_ACCELERATION
@export var ground_deceleration: float = PlayerMovementSpec.GROUND_DECELERATION
@export var air_acceleration: float = PlayerMovementSpec.AIR_ACCELERATION
@export var air_deceleration: float = PlayerMovementSpec.AIR_DECELERATION
@export var turn_speed: float = PlayerMovementSpec.TURN_SPEED

@export_group("Slopes, Curbs & Bounds")
@export var max_slope_angle_deg: float = PlayerMovementSpec.MAX_SLOPE_ANGLE_DEG
@export var floor_snap_m: float = PlayerMovementSpec.FLOOR_SNAP_LENGTH_M
@export var max_step_height_m: float = PlayerMovementSpec.MAX_STEP_HEIGHT_M
@export var enforce_block_bounds: bool = true

@export_group("Online Prediction")
@export var online_mode: bool = false
@export var reconcile_deadband_m: float = 0.03
@export var reconcile_snap_threshold_m: float = 1.50
@export var reconcile_smoothing_speed: float = 15.0

const MAX_PREDICTION_HISTORY: int = 64

var _collision_shape: CollisionShape3D
var _visual_rig: PlayerVisualRig
var _camera_rig: PlayerCameraRig

var _controls_enabled: bool = true
var _online_paused: bool = false
var _kin_state: Dictionary = PlayerKinematics.new_state()

var _sim_client: CitySimEnetClient = null
var _pred_seq: int = 0
var _pred_history: Array[Dictionary] = []
var _last_acked_server_tick: int = -1
var _tick_substep_accum: int = 0
var _cmd_accum_axes: Vector2 = Vector2.ZERO
var _cmd_accum_sprint: bool = false
var _cmd_accum_jump: bool = false
var _visual_err_offset: Vector3 = Vector3.ZERO
var _last_reconcile_error_m: float = 0.0
var _reconcile_snap_count: int = 0
var _bounds_min: Vector3 = OaklandBlockSpec.PLAYER_WORLD_BOUNDS_MIN
var _bounds_max: Vector3 = OaklandBlockSpec.PLAYER_WORLD_BOUNDS_MAX


func _ready() -> void:
	PlayerKinematics.configure_body(self, _build_kin_config())
	_collision_shape = get_node_or_null("CollisionShape3D") as CollisionShape3D
	_visual_rig = get_node_or_null("VisualRoot") as PlayerVisualRig
	_camera_rig = get_node_or_null("CameraPivot") as PlayerCameraRig


func _build_kin_config() -> Dictionary:
	return {
		"walk_speed": walk_speed,
		"sprint_speed": sprint_speed,
		"jump_velocity": jump_velocity,
		"gravity": gravity,
		"coyote_time_s": coyote_time_s,
		"ground_acceleration": ground_acceleration,
		"ground_deceleration": ground_deceleration,
		"air_acceleration": air_acceleration,
		"air_deceleration": air_deceleration,
		"max_slope_angle_deg": max_slope_angle_deg,
		"floor_snap_m": floor_snap_m,
		"max_step_height_m": max_step_height_m,
		"enforce_block_bounds": enforce_block_bounds,
		"bounds_min": _bounds_min,
		"bounds_max": _bounds_max
	}


func _physics_process(delta: float) -> void:
	var cfg := _build_kin_config()

	# Smoothly decay any minor prediction reconciliation error on visual & camera framing
	if not _visual_err_offset.is_zero_approx():
		var decay := exp(-reconcile_smoothing_speed * delta)
		_visual_err_offset *= decay
		if _visual_err_offset.length() < 0.002:
			_visual_err_offset = Vector3.ZERO
		if _visual_rig != null:
			_visual_rig.position = Vector3(_visual_err_offset.x, _visual_rig.position.y, _visual_err_offset.z)

	if online_mode:
		_process_online_physics(delta, cfg)
		return

	if not _controls_enabled:
		var res_idle := PlayerKinematics.step_body(self, _kin_state, Vector2.ZERO, 0.0, false, false, delta, cfg)
		if _visual_rig != null:
			_visual_rig.update_locomotion(get_horizontal_speed(), walk_speed, sprint_speed, velocity.y, bool(res_idle["on_floor"]), false, delta)
		return

	var move_input := Input.get_vector(
		PlayerMovementSpec.ACTION_MOVE_LEFT,
		PlayerMovementSpec.ACTION_MOVE_RIGHT,
		PlayerMovementSpec.ACTION_MOVE_FORWARD,
		PlayerMovementSpec.ACTION_MOVE_BACKWARD
	)
	var cam_yaw := _camera_rig.get_camera_yaw() if _camera_rig != null else 0.0
	var sprint_held := Input.is_action_pressed(PlayerMovementSpec.ACTION_SPRINT)
	var jump_held := Input.is_action_pressed(PlayerMovementSpec.ACTION_JUMP)
	var step_res := PlayerKinematics.step_body(self, _kin_state, move_input, cam_yaw, sprint_held, jump_held, delta, cfg)

	_apply_step_visuals(step_res, delta)


func _process_online_physics(delta: float, cfg: Dictionary) -> void:
	if _online_paused:
		velocity = Vector3.ZERO
		if _visual_rig != null:
			_visual_rig.update_locomotion(0.0, walk_speed, sprint_speed, 0.0, is_on_floor(), false, delta)
		return

	var move_input := Vector2.ZERO
	var sprint_held := false
	var jump_held := false
	if _controls_enabled:
		move_input = Input.get_vector(
			PlayerMovementSpec.ACTION_MOVE_LEFT,
			PlayerMovementSpec.ACTION_MOVE_RIGHT,
			PlayerMovementSpec.ACTION_MOVE_FORWARD,
			PlayerMovementSpec.ACTION_MOVE_BACKWARD
		)
		sprint_held = Input.is_action_pressed(PlayerMovementSpec.ACTION_SPRINT)
		jump_held = Input.is_action_pressed(PlayerMovementSpec.ACTION_JUMP)

	var cam_yaw := _camera_rig.get_camera_yaw() if _camera_rig != null else 0.0
	var step_res := PlayerKinematics.step_body(self, _kin_state, move_input, cam_yaw, sprint_held, jump_held, delta, cfg)
	_apply_step_visuals(step_res, delta)

	# Align ENet INPUT_CMD emission cleanly to 30 Hz even when client physics runs at 60 Hz
	var substeps := maxi(1, roundi(SimProtocol.SIM_TICK_DT / maxf(delta, 0.001)))
	if _tick_substep_accum == 0:
		_cmd_accum_axes = move_input
		_cmd_accum_sprint = sprint_held
		_cmd_accum_jump = jump_held
	else:
		if move_input.length_squared() > _cmd_accum_axes.length_squared():
			_cmd_accum_axes = move_input
		_cmd_accum_sprint = _cmd_accum_sprint or sprint_held
		_cmd_accum_jump = _cmd_accum_jump or jump_held
	_tick_substep_accum += 1

	if _tick_substep_accum >= substeps:
		_tick_substep_accum = 0
		_pred_seq += 1
		var btns := 0
		if _cmd_accum_sprint:
			btns |= SimProtocol.BTN_SPRINT
		if _cmd_accum_jump:
			btns |= SimProtocol.BTN_JUMP
		if _sim_client != null and _sim_client.is_sim_authenticated():
			_sim_client.send_input_cmd(_pred_seq, _cmd_accum_axes, cam_yaw, btns)
		_pred_history.append({
			"seq": _pred_seq,
			"move_axes": _cmd_accum_axes,
			"cam_yaw": cam_yaw,
			"sprint": _cmd_accum_sprint,
			"jump": _cmd_accum_jump,
			"prev_jump_held": bool(_kin_state.get("prev_jump_held", false)),
			"post_pos": global_position,
			"post_vel": velocity
		})
		while _pred_history.size() > MAX_PREDICTION_HISTORY:
			_pred_history.pop_front()


func _apply_step_visuals(step_res: Dictionary, delta: float) -> void:
	var step_dy := float(step_res.get("step_delta_y", 0.0))
	if step_dy > 0.0:
		if _visual_rig != null:
			_visual_rig.apply_step_offset(step_dy)
		if _camera_rig != null:
			_camera_rig.notify_step_offset(step_dy)

	if _visual_rig != null:
		if bool(step_res.get("has_input", false)):
			var target_facing := float(step_res.get("facing_yaw", _visual_rig.rotation.y))
			var turn_alpha := 1.0 - exp(-turn_speed * delta)
			_visual_rig.rotation.y = lerp_angle(_visual_rig.rotation.y, target_facing, turn_alpha)
		_visual_rig.update_locomotion(
			get_horizontal_speed(),
			walk_speed,
			sprint_speed,
			velocity.y,
			bool(step_res.get("on_floor", false)),
			bool(step_res.get("sprinting", false)),
			delta
		)


func bind_online_sim(sim_client: CitySimEnetClient) -> void:
	online_mode = true
	_sim_client = sim_client
	if sim_client != null:
		_pred_seq = maxi(_pred_seq, sim_client.get_initial_ack_seq())
	_pred_history.clear()
	_last_acked_server_tick = -1
	_tick_substep_accum = 0
	_visual_err_offset = Vector3.ZERO


func set_online_paused(paused: bool) -> void:
	_online_paused = paused


func apply_authoritative_snapshot(snap: Dictionary) -> void:
	if snap.is_empty():
		return
	var s_tick := int(snap.get("server_tick", 0))
	if _last_acked_server_tick >= 0 and not SimProtocol.is_seq_newer(s_tick, _last_acked_server_tick) and s_tick != _last_acked_server_tick:
		return
	_last_acked_server_tick = s_tick

	var ack_seq := int(snap.get("ack_seq", 0))
	var server_pos: Vector3 = snap.get("pos", global_position)
	var server_vel: Vector3 = snap.get("vel", Vector3.ZERO)

	# Locate stored prediction matching ack_seq
	var ack_idx := -1
	for i: int in range(_pred_history.size()):
		if int(_pred_history[i]["seq"]) == ack_seq:
			ack_idx = i
			break

	var err_dist := 0.0
	var ack_prev_jump := false
	var force_snap := false
	if ack_idx >= 0:
		var pred_at_ack: Vector3 = _pred_history[ack_idx]["post_pos"] as Vector3
		ack_prev_jump = bool(_pred_history[ack_idx].get("prev_jump_held", false))
		err_dist = pred_at_ack.distance_to(server_pos)
		_pred_history = _pred_history.slice(ack_idx + 1)
	else:
		# No matching ack (initial snapshot, already-trimmed ack, or ring overflow):
		# trim acknowledged/older entries, then ALWAYS evaluate divergence against server_pos.
		while not _pred_history.is_empty() and not SimProtocol.is_seq_newer(int(_pred_history[0]["seq"]), ack_seq):
			ack_prev_jump = bool(_pred_history[0].get("prev_jump_held", false))
			_pred_history.pop_front()
		err_dist = global_position.distance_to(server_pos)
		if _pred_history.size() >= MAX_PREDICTION_HISTORY:
			# Ring overflow: server ack fell past the entire 64-entry history, so replaying stale inputs is unsafe.
			force_snap = true

	_last_reconcile_error_m = err_dist
	if err_dist <= reconcile_deadband_m:
		return

	var prev_world := global_position
	var cfg := _build_kin_config()
	var sub_dt := get_physics_process_delta_time()
	if sub_dt <= 0.001:
		sub_dt = SimProtocol.SIM_TICK_DT
	var substeps := maxi(1, roundi(SimProtocol.SIM_TICK_DT / sub_dt))
	var server_flags := int(snap.get("flags", 0))
	var server_grounded := (server_flags & SimProtocol.STATE_GROUNDED) != 0

	# Authoritative reset: server always wins
	global_position = server_pos
	velocity = server_vel
	if server_grounded:
		floor_snap_length = floor_snap_m
		apply_floor_snap()

	if force_snap or err_dist > reconcile_snap_threshold_m:
		_pred_history.clear()
		_kin_state["coyote_timer"] = coyote_time_s if server_grounded else 0.0
		_kin_state["prev_jump_held"] = ack_prev_jump
		_visual_err_offset = Vector3.ZERO
		_reconcile_snap_count += 1
		return

	# Replay unacknowledged predictions over authoritative server state cleanly
	var replay_state := _kin_state.duplicate()
	replay_state["coyote_timer"] = coyote_time_s if server_grounded else 0.0
	replay_state["prev_jump_held"] = ack_prev_jump
	for entry: Dictionary in _pred_history:
		for _s: int in range(substeps):
			PlayerKinematics.step_body(
				self,
				replay_state,
				entry["move_axes"] as Vector2,
				float(entry["cam_yaw"]),
				bool(entry["sprint"]),
				bool(entry["jump"]),
				sub_dt,
				cfg
			)
		entry["post_pos"] = global_position
		entry["post_vel"] = velocity
	_kin_state = replay_state

	var diff := prev_world - global_position
	if diff.length() <= reconcile_snap_threshold_m:
		_visual_err_offset = Vector3(diff.x, 0.0, diff.z)
	else:
		_visual_err_offset = Vector3.ZERO


func get_last_reconcile_error_m() -> float:
	return _last_reconcile_error_m


func get_reconcile_snap_count() -> int:
	return _reconcile_snap_count


func get_prediction_history_size() -> int:
	return _pred_history.size()


func set_walkable_bounds(min_v: Vector3, max_v: Vector3) -> void:
	_bounds_min = min_v
	_bounds_max = max_v


func teleport_to_spawn(spawn_pos: Vector3, facing_yaw_rad: float = 0.0) -> void:
	global_position = spawn_pos
	velocity = Vector3.ZERO
	_kin_state = PlayerKinematics.new_state(facing_yaw_rad)
	if _visual_rig != null:
		_visual_rig.rotation.y = facing_yaw_rad
	if _camera_rig != null:
		_camera_rig.reset_camera_immediate(facing_yaw_rad)


func set_controls_enabled(enabled: bool) -> void:
	_controls_enabled = enabled
	if _camera_rig != null:
		_camera_rig.set_active_rig(enabled)


func is_controls_enabled() -> bool:
	return _controls_enabled


func is_sprinting() -> bool:
	return bool(_kin_state.get("is_sprinting", false))


func get_horizontal_speed() -> float:
	return Vector2(velocity.x, velocity.z).length()


func get_camera_rig() -> PlayerCameraRig:
	return _camera_rig


func get_visual_rig() -> PlayerVisualRig:
	return _visual_rig


func get_collision_shape() -> CollisionShape3D:
	return _collision_shape
