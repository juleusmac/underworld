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
var _kin_state: Dictionary = PlayerKinematics.new_state()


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
		"enforce_block_bounds": enforce_block_bounds
	}


func _physics_process(delta: float) -> void:
	var cfg := _build_kin_config()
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
