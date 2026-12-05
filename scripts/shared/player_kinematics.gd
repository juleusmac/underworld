class_name PlayerKinematics
extends RefCounted
## Pure shared CharacterBody3D locomotion, jump edge, curb step-up, and boundary containment solver.
## Zero visual, UI, SQLite, or input-polling dependencies — safe for both headless server and client.


static func default_config() -> Dictionary:
	return {
		"walk_speed": PlayerMovementSpec.WALK_SPEED,
		"sprint_speed": PlayerMovementSpec.SPRINT_SPEED,
		"jump_velocity": PlayerMovementSpec.JUMP_VELOCITY,
		"gravity": PlayerMovementSpec.GRAVITY,
		"coyote_time_s": PlayerMovementSpec.COYOTE_TIME_S,
		"ground_acceleration": PlayerMovementSpec.GROUND_ACCELERATION,
		"ground_deceleration": PlayerMovementSpec.GROUND_DECELERATION,
		"air_acceleration": PlayerMovementSpec.AIR_ACCELERATION,
		"air_deceleration": PlayerMovementSpec.AIR_DECELERATION,
		"max_slope_angle_deg": PlayerMovementSpec.MAX_SLOPE_ANGLE_DEG,
		"floor_snap_m": PlayerMovementSpec.FLOOR_SNAP_LENGTH_M,
		"max_step_height_m": PlayerMovementSpec.MAX_STEP_HEIGHT_M,
		"enforce_block_bounds": true,
		"bounds_min": OaklandBlockSpec.PLAYER_WORLD_BOUNDS_MIN,
		"bounds_max": OaklandBlockSpec.PLAYER_WORLD_BOUNDS_MAX
	}


static func new_state(initial_facing_yaw: float = 0.0) -> Dictionary:
	return {
		"coyote_timer": 0.0,
		"prev_jump_held": false,
		"is_sprinting": false,
		"facing_yaw": initial_facing_yaw,
		"last_wish_dir": Vector3.FORWARD,
		"step_delta_y": 0.0
	}


static func configure_body(body: CharacterBody3D, cfg: Dictionary = {}) -> void:
	body.collision_layer = PlayerMovementSpec.COLLISION_LAYER_PLAYER
	body.collision_mask = PlayerMovementSpec.COLLISION_MASK_WORLD
	body.floor_stop_on_slope = true
	body.floor_constant_speed = true
	body.floor_block_on_wall = true
	body.floor_max_angle = deg_to_rad(float(cfg.get("max_slope_angle_deg", PlayerMovementSpec.MAX_SLOPE_ANGLE_DEG)))
	body.floor_snap_length = float(cfg.get("floor_snap_m", PlayerMovementSpec.FLOOR_SNAP_LENGTH_M))


static func step_body(
	body: CharacterBody3D,
	state: Dictionary,
	move_axes: Vector2,
	cam_yaw: float,
	sprint_held: bool,
	jump_held: bool,
	delta: float,
	cfg: Dictionary = {}
) -> Dictionary:
	var walk_speed := float(cfg.get("walk_speed", PlayerMovementSpec.WALK_SPEED))
	var sprint_speed := float(cfg.get("sprint_speed", PlayerMovementSpec.SPRINT_SPEED))
	var jump_velocity := float(cfg.get("jump_velocity", PlayerMovementSpec.JUMP_VELOCITY))
	var gravity := float(cfg.get("gravity", PlayerMovementSpec.GRAVITY))
	var coyote_time_s := float(cfg.get("coyote_time_s", PlayerMovementSpec.COYOTE_TIME_S))
	var ground_accel := float(cfg.get("ground_acceleration", PlayerMovementSpec.GROUND_ACCELERATION))
	var ground_decel := float(cfg.get("ground_deceleration", PlayerMovementSpec.GROUND_DECELERATION))
	var air_accel := float(cfg.get("air_acceleration", PlayerMovementSpec.AIR_ACCELERATION))
	var air_decel := float(cfg.get("air_deceleration", PlayerMovementSpec.AIR_DECELERATION))
	var max_slope_deg := float(cfg.get("max_slope_angle_deg", PlayerMovementSpec.MAX_SLOPE_ANGLE_DEG))
	var floor_snap_m := float(cfg.get("floor_snap_m", PlayerMovementSpec.FLOOR_SNAP_LENGTH_M))
	var max_step_height := float(cfg.get("max_step_height_m", PlayerMovementSpec.MAX_STEP_HEIGHT_M))
	var enforce_bounds := bool(cfg.get("enforce_block_bounds", true))
	var bounds_min := cfg.get("bounds_min", OaklandBlockSpec.PLAYER_WORLD_BOUNDS_MIN) as Vector3
	var bounds_max := cfg.get("bounds_max", OaklandBlockSpec.PLAYER_WORLD_BOUNDS_MAX) as Vector3

	body.floor_max_angle = deg_to_rad(max_slope_deg)
	var was_on_floor := body.is_on_floor()
	var coyote_timer := float(state.get("coyote_timer", 0.0))
	if was_on_floor:
		coyote_timer = coyote_time_s
	else:
		coyote_timer = maxf(0.0, coyote_timer - delta)

	# Rising-edge jump trigger so held jump buttons never air-jump or auto-bunnyhop
	var prev_jump := bool(state.get("prev_jump_held", false))
	var jump_edge := jump_held and not prev_jump
	state["prev_jump_held"] = jump_held

	var jumped_this_tick := false
	if jump_edge and (was_on_floor or coyote_timer > 0.0):
		body.velocity.y = jump_velocity
		coyote_timer = 0.0
		jumped_this_tick = true
	elif not was_on_floor:
		body.velocity.y -= gravity * delta

	body.floor_snap_length = 0.0 if jumped_this_tick else floor_snap_m

	var clean_axes := move_axes
	if clean_axes.length() > 1.0:
		clean_axes = clean_axes.normalized()
	var analog_mag := clampf(clean_axes.length(), 0.0, 1.0)

	var cam_basis := Basis(Vector3.UP, cam_yaw)
	var cam_forward := Vector3(-cam_basis.z.x, 0.0, -cam_basis.z.z).normalized()
	var cam_right := Vector3(cam_basis.x.x, 0.0, cam_basis.x.z).normalized()
	var wish_dir := cam_right * clean_axes.x - cam_forward * clean_axes.y
	var has_input := analog_mag > 0.05 and wish_dir.length_squared() > 0.001

	var sprinting := has_input and sprint_held
	var target_speed := (sprint_speed if sprinting else walk_speed) * analog_mag
	var target_vel_xz := wish_dir.normalized() * target_speed if has_input else Vector3.ZERO

	var accel_rate := (ground_accel if was_on_floor else air_accel) if has_input else (ground_decel if was_on_floor else air_decel)
	var cur_xz := Vector3(body.velocity.x, 0.0, body.velocity.z).move_toward(target_vel_xz, accel_rate * delta)
	# Defense-in-depth horizontal velocity ceiling
	if cur_xz.length() > sprint_speed + 0.05:
		cur_xz = cur_xz.normalized() * sprint_speed
	body.velocity.x = cur_xz.x
	body.velocity.z = cur_xz.z

	var pre_pos := body.global_position
	var pre_vel := body.velocity
	body.move_and_slide()

	var step_delta_y := 0.0
	if was_on_floor and not jumped_this_tick and cur_xz.length() > 0.20 and body.is_on_wall():
		step_delta_y = _try_step_up(body, pre_pos, pre_vel, delta, max_step_height)

	if enforce_bounds:
		_enforce_block_containment(body, bounds_min, bounds_max)

	var wish_norm: Vector3 = wish_dir.normalized() if has_input else (state.get("last_wish_dir", Vector3.FORWARD) as Vector3)
	if has_input:
		state["last_wish_dir"] = wish_norm
		state["facing_yaw"] = atan2(-wish_norm.x, -wish_norm.z)

	state["coyote_timer"] = coyote_timer
	state["is_sprinting"] = sprinting
	state["step_delta_y"] = step_delta_y

	return {
		"has_input": has_input,
		"wish_dir": wish_norm,
		"sprinting": sprinting,
		"jumped": jumped_this_tick,
		"step_delta_y": step_delta_y,
		"on_floor": body.is_on_floor(),
		"facing_yaw": float(state.get("facing_yaw", 0.0))
	}


static func _try_step_up(
	body: CharacterBody3D,
	pre_pos: Vector3,
	pre_vel: Vector3,
	delta: float,
	max_step_height_m: float
) -> float:
	var horiz_vel := Vector3(pre_vel.x, 0.0, pre_vel.z)
	var desired_step := horiz_vel * delta
	if desired_step.length() < 0.005:
		return 0.0

	var post_xz := Vector3(body.global_position.x - pre_pos.x, 0.0, body.global_position.z - pre_pos.z)
	if post_xz.length() >= desired_step.length() * 0.85:
		return 0.0

	var body_rid := body.get_rid()
	var basis_only := Transform3D(body.global_transform.basis, pre_pos)

	# 1. Probe upward clearance (up to max_step_height_m)
	var p_up := PhysicsTestMotionParameters3D.new()
	p_up.from = basis_only
	p_up.motion = Vector3.UP * max_step_height_m
	p_up.margin = body.safe_margin
	var r_up := PhysicsTestMotionResult3D.new()
	var hit_up := PhysicsServer3D.body_test_motion(body_rid, p_up, r_up)
	var lift_y := r_up.get_travel().y if hit_up else max_step_height_m
	if lift_y < 0.04:
		return 0.0

	# 2. Probe forward at elevated height
	var dir_xz := horiz_vel.normalized()
	var forward_dist := maxf(desired_step.length(), 0.08)
	var lifted_xform := Transform3D(body.global_transform.basis, pre_pos + Vector3(0.0, lift_y, 0.0))
	var p_fwd := PhysicsTestMotionParameters3D.new()
	p_fwd.from = lifted_xform
	p_fwd.motion = dir_xz * forward_dist
	p_fwd.margin = body.safe_margin
	var r_fwd := PhysicsTestMotionResult3D.new()
	var hit_fwd := PhysicsServer3D.body_test_motion(body_rid, p_fwd, r_fwd)
	var fwd_travel := r_fwd.get_travel() if hit_fwd else p_fwd.motion
	if fwd_travel.length() <= post_xz.length() + 0.01:
		return 0.0

	# 3. Probe downward onto walkable step/sidewalk surface
	var p_down := PhysicsTestMotionParameters3D.new()
	p_down.from = lifted_xform.translated(fwd_travel)
	p_down.motion = Vector3.DOWN * (lift_y + 0.05)
	p_down.margin = body.safe_margin
	var r_down := PhysicsTestMotionResult3D.new()
	var hit_down := PhysicsServer3D.body_test_motion(body_rid, p_down, r_down)
	if not hit_down:
		return 0.0

	var floor_normal := r_down.get_collision_normal()
	if floor_normal.angle_to(Vector3.UP) > body.floor_max_angle:
		return 0.0

	var actual_step_advance := fwd_travel
	if actual_step_advance.length() > desired_step.length():
		actual_step_advance = dir_xz * desired_step.length()

	var step_pos := p_down.from.origin + r_down.get_travel()
	var delta_y := step_pos.y - pre_pos.y
	if delta_y <= 0.015 or delta_y > max_step_height_m + 0.02:
		return 0.0

	body.global_position = Vector3(pre_pos.x + actual_step_advance.x, step_pos.y, pre_pos.z + actual_step_advance.z)
	body.velocity = Vector3(pre_vel.x, 0.0, pre_vel.z)
	body.apply_floor_snap()
	return delta_y


static func _enforce_block_containment(
	body: CharacterBody3D,
	min_b: Vector3 = OaklandBlockSpec.PLAYER_WORLD_BOUNDS_MIN,
	max_b: Vector3 = OaklandBlockSpec.PLAYER_WORLD_BOUNDS_MAX
) -> void:
	if body.global_position.y < min_b.y:
		body.global_position = OaklandBlockSpec.DEFAULT_SPAWN_POS
		body.velocity = Vector3.ZERO
		return
	var clamped_x := clampf(body.global_position.x, min_b.x, max_b.x)
	var clamped_z := clampf(body.global_position.z, min_b.z, max_b.z)
	if not is_equal_approx(clamped_x, body.global_position.x):
		body.global_position.x = clamped_x
		body.velocity.x = 0.0
	if not is_equal_approx(clamped_z, body.global_position.z):
		body.global_position.z = clamped_z
		body.velocity.z = 0.0
