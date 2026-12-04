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

var _collision_shape: CollisionShape3D
var _visual_rig: PlayerVisualRig
var _camera_rig: PlayerCameraRig

var _controls_enabled: bool = true
var _coyote_timer: float = 0.0
var _is_sprinting: bool = false
var _last_wish_dir: Vector3 = Vector3.FORWARD


func _ready() -> void:
	floor_stop_on_slope = true
	floor_constant_speed = true
	floor_block_on_wall = true
	floor_max_angle = deg_to_rad(max_slope_angle_deg)
	floor_snap_length = floor_snap_m

	_collision_shape = get_node_or_null("CollisionShape3D") as CollisionShape3D
	_visual_rig = get_node_or_null("VisualRoot") as PlayerVisualRig
	_camera_rig = get_node_or_null("CameraPivot") as PlayerCameraRig


func _physics_process(delta: float) -> void:
	floor_max_angle = deg_to_rad(max_slope_angle_deg)

	if not _controls_enabled:
		var slow_xz := Vector3(velocity.x, 0.0, velocity.z).move_toward(Vector3.ZERO, ground_deceleration * delta)
		velocity.x = slow_xz.x
		velocity.z = slow_xz.z
		if not is_on_floor():
			velocity.y -= gravity * delta
		_is_sprinting = false
		floor_snap_length = floor_snap_m
		move_and_slide()
		if _visual_rig != null:
			_visual_rig.update_locomotion(slow_xz.length(), walk_speed, sprint_speed, velocity.y, is_on_floor(), false, delta)
		return

	var was_on_floor := is_on_floor()
	if was_on_floor:
		_coyote_timer = coyote_time_s
	else:
		_coyote_timer = maxf(0.0, _coyote_timer - delta)

	var jumped_this_tick := false
	if Input.is_action_just_pressed(PlayerMovementSpec.ACTION_JUMP) and (was_on_floor or _coyote_timer > 0.0):
		velocity.y = jump_velocity
		_coyote_timer = 0.0
		jumped_this_tick = true
	elif not was_on_floor:
		velocity.y -= gravity * delta

	floor_snap_length = 0.0 if jumped_this_tick else floor_snap_m

	# Camera-relative horizontal locomotion vector
	var move_input := Input.get_vector(
		PlayerMovementSpec.ACTION_MOVE_LEFT,
		PlayerMovementSpec.ACTION_MOVE_RIGHT,
		PlayerMovementSpec.ACTION_MOVE_FORWARD,
		PlayerMovementSpec.ACTION_MOVE_BACKWARD
	)
	var analog_mag := clampf(move_input.length(), 0.0, 1.0)
	var cam_yaw := _camera_rig.get_camera_yaw() if _camera_rig != null else 0.0
	var cam_basis := Basis(Vector3.UP, cam_yaw)
	var cam_forward := Vector3(-cam_basis.z.x, 0.0, -cam_basis.z.z).normalized()
	var cam_right := Vector3(cam_basis.x.x, 0.0, cam_basis.x.z).normalized()
	var wish_dir := cam_right * move_input.x - cam_forward * move_input.y
	var has_input := analog_mag > 0.05 and wish_dir.length_squared() > 0.001

	_is_sprinting = has_input and Input.is_action_pressed(PlayerMovementSpec.ACTION_SPRINT)
	var target_speed := (sprint_speed if _is_sprinting else walk_speed) * analog_mag
	var target_vel_xz := wish_dir.normalized() * target_speed if has_input else Vector3.ZERO

	var accel_rate := (ground_acceleration if was_on_floor else air_acceleration) if has_input else (ground_deceleration if was_on_floor else air_deceleration)
	var cur_xz := Vector3(velocity.x, 0.0, velocity.z).move_toward(target_vel_xz, accel_rate * delta)
	velocity.x = cur_xz.x
	velocity.z = cur_xz.z

	var pre_pos := global_position
	var pre_vel := velocity
	move_and_slide()

	if was_on_floor and not jumped_this_tick and cur_xz.length() > 0.20 and is_on_wall():
		_try_step_up(pre_pos, pre_vel, delta)

	if enforce_block_bounds:
		_enforce_block_containment()

	# Smoothly rotate VisualRoot toward active movement direction
	if has_input:
		_last_wish_dir = wish_dir.normalized()
	var final_xz := Vector3(velocity.x, 0.0, velocity.z)
	if _visual_rig != null:
		if has_input:
			var target_facing := atan2(-_last_wish_dir.x, -_last_wish_dir.z)
			var turn_alpha := 1.0 - exp(-turn_speed * delta)
			_visual_rig.rotation.y = lerp_angle(_visual_rig.rotation.y, target_facing, turn_alpha)
		_visual_rig.update_locomotion(final_xz.length(), walk_speed, sprint_speed, velocity.y, is_on_floor(), _is_sprinting, delta)


func _try_step_up(pre_pos: Vector3, pre_vel: Vector3, delta: float) -> void:
	var horiz_vel := Vector3(pre_vel.x, 0.0, pre_vel.z)
	var desired_step := horiz_vel * delta
	if desired_step.length() < 0.005:
		return

	var post_xz := Vector3(global_position.x - pre_pos.x, 0.0, global_position.z - pre_pos.z)
	if post_xz.length() >= desired_step.length() * 0.85:
		return

	var body_rid := get_rid()
	var basis_only := Transform3D(global_transform.basis, pre_pos)

	# 1. Probe upward clearance (up to max_step_height_m)
	var p_up := PhysicsTestMotionParameters3D.new()
	p_up.from = basis_only
	p_up.motion = Vector3.UP * max_step_height_m
	p_up.margin = safe_margin
	var r_up := PhysicsTestMotionResult3D.new()
	var hit_up := PhysicsServer3D.body_test_motion(body_rid, p_up, r_up)
	var lift_y := r_up.get_travel().y if hit_up else max_step_height_m
	if lift_y < 0.04:
		return

	# 2. Probe forward at elevated height (ensure enough probe reach to clear rounded capsule contact lip)
	var dir_xz := horiz_vel.normalized()
	var forward_dist := maxf(desired_step.length(), 0.08)
	var lifted_xform := Transform3D(global_transform.basis, pre_pos + Vector3(0.0, lift_y, 0.0))
	var p_fwd := PhysicsTestMotionParameters3D.new()
	p_fwd.from = lifted_xform
	p_fwd.motion = dir_xz * forward_dist
	p_fwd.margin = safe_margin
	var r_fwd := PhysicsTestMotionResult3D.new()
	var hit_fwd := PhysicsServer3D.body_test_motion(body_rid, p_fwd, r_fwd)
	var fwd_travel := r_fwd.get_travel() if hit_fwd else p_fwd.motion
	if fwd_travel.length() <= post_xz.length() + 0.01:
		return

	# 3. Probe downward back onto step/sidewalk surface
	var p_down := PhysicsTestMotionParameters3D.new()
	p_down.from = lifted_xform.translated(fwd_travel)
	p_down.motion = Vector3.DOWN * (lift_y + 0.05)
	p_down.margin = safe_margin
	var r_down := PhysicsTestMotionResult3D.new()
	var hit_down := PhysicsServer3D.body_test_motion(body_rid, p_down, r_down)
	if not hit_down:
		return

	var floor_normal := r_down.get_collision_normal()
	if floor_normal.angle_to(Vector3.UP) > floor_max_angle:
		return

	var actual_step_advance := fwd_travel
	if actual_step_advance.length() > desired_step.length():
		actual_step_advance = dir_xz * desired_step.length()

	var step_pos := p_down.from.origin + r_down.get_travel()
	var delta_y := step_pos.y - pre_pos.y
	if delta_y <= 0.015 or delta_y > max_step_height_m + 0.02:
		return

	global_position = Vector3(pre_pos.x + actual_step_advance.x, step_pos.y, pre_pos.z + actual_step_advance.z)
	velocity = Vector3(pre_vel.x, 0.0, pre_vel.z)
	apply_floor_snap()

	if _visual_rig != null:
		_visual_rig.apply_step_offset(delta_y)
	if _camera_rig != null:
		_camera_rig.notify_step_offset(delta_y)


func _enforce_block_containment() -> void:
	var min_b := OaklandBlockSpec.PLAYER_WORLD_BOUNDS_MIN
	var max_b := OaklandBlockSpec.PLAYER_WORLD_BOUNDS_MAX
	if global_position.y < min_b.y:
		teleport_to_spawn(OaklandBlockSpec.DEFAULT_SPAWN_POS)
		return
	var clamped_x := clampf(global_position.x, min_b.x, max_b.x)
	var clamped_z := clampf(global_position.z, min_b.z, max_b.z)
	if not is_equal_approx(clamped_x, global_position.x):
		global_position.x = clamped_x
		velocity.x = 0.0
	if not is_equal_approx(clamped_z, global_position.z):
		global_position.z = clamped_z
		velocity.z = 0.0


func teleport_to_spawn(spawn_pos: Vector3, facing_yaw_rad: float = 0.0) -> void:
	global_position = spawn_pos
	velocity = Vector3.ZERO
	_coyote_timer = 0.0
	_is_sprinting = false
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
	return _is_sprinting


func get_horizontal_speed() -> float:
	return Vector2(velocity.x, velocity.z).length()


func get_camera_rig() -> PlayerCameraRig:
	return _camera_rig


func get_visual_rig() -> PlayerVisualRig:
	return _visual_rig


func get_collision_shape() -> CollisionShape3D:
	return _collision_shape
