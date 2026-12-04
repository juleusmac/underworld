class_name PlayerCameraRig
extends Node3D
## Third-person SpringArm3D + Camera3D orbit and collision-safe follow rig.
## Supports smooth mouse-look (capture on left-click OR right-mouse hold), keyboard arrows,
## gamepad right-stick, scroll-wheel distance, and instant/smooth camera reset.

@export_group("Orbit & Sensitivity")
@export var mouse_sensitivity: float = PlayerMovementSpec.CAMERA_DEFAULT_SENSITIVITY
@export var controller_look_speed_deg: float = PlayerMovementSpec.CAMERA_CONTROLLER_LOOK_DEG_PER_SEC
@export var min_pitch_deg: float = PlayerMovementSpec.CAMERA_MIN_PITCH_DEG
@export var max_pitch_deg: float = PlayerMovementSpec.CAMERA_MAX_PITCH_DEG
@export var default_pitch_deg: float = PlayerMovementSpec.CAMERA_DEFAULT_PITCH_DEG
@export var default_yaw_deg: float = 0.0
@export var capture_cursor_on_left_click: bool = true

@export_group("SpringArm & Follow")
@export var pivot_height_m: float = PlayerMovementSpec.CAMERA_PIVOT_HEIGHT_M
@export var camera_distance: float = PlayerMovementSpec.CAMERA_DEFAULT_DISTANCE_M
@export var min_camera_distance: float = PlayerMovementSpec.CAMERA_MIN_DISTANCE_M
@export var max_camera_distance: float = PlayerMovementSpec.CAMERA_MAX_DISTANCE_M
@export var zoom_step: float = PlayerMovementSpec.CAMERA_ZOOM_STEP_M
@export var collision_margin_m: float = PlayerMovementSpec.CAMERA_COLLISION_MARGIN_M
@export var rotation_smoothing: float = PlayerMovementSpec.CAMERA_ROTATION_SMOOTHING
@export var follow_smoothing: float = PlayerMovementSpec.CAMERA_FOLLOW_SMOOTHING
@export var distance_smoothing: float = PlayerMovementSpec.CAMERA_DISTANCE_SMOOTHING

var _spring_arm: SpringArm3D
var _camera: Camera3D

var _rig_active: bool = true
var _rmb_orbiting: bool = false
var _cursor_captured: bool = false

var _target_yaw: float = 0.0
var _current_yaw: float = 0.0
var _target_pitch: float = 0.0
var _current_pitch: float = 0.0
var _target_distance: float = PlayerMovementSpec.CAMERA_DEFAULT_DISTANCE_M
var _current_distance: float = PlayerMovementSpec.CAMERA_DEFAULT_DISTANCE_M
var _step_y_offset: float = 0.0


func _ready() -> void:
	rotation_order = EULER_ORDER_YXZ
	_spring_arm = get_node_or_null("SpringArm3D") as SpringArm3D
	_camera = get_node_or_null("SpringArm3D/Camera3D") as Camera3D

	if _spring_arm != null:
		if _spring_arm.shape == null:
			var arm_shape := SphereShape3D.new()
			arm_shape.radius = collision_margin_m
			_spring_arm.shape = arm_shape
		if get_parent() is PhysicsBody3D:
			_spring_arm.add_excluded_object((get_parent() as PhysicsBody3D).get_rid())

	reset_camera_immediate()


func _exit_tree() -> void:
	_release_cursor()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		_release_cursor()


func _unhandled_input(event: InputEvent) -> void:
	if not _rig_active:
		return

	if event.is_action_pressed(PlayerMovementSpec.ACTION_CAMERA_RESET):
		reset_camera()
		return

	if event.is_action_pressed(PlayerMovementSpec.ACTION_CAMERA_ZOOM_IN):
		adjust_distance(-zoom_step)
		return

	if event.is_action_pressed(PlayerMovementSpec.ACTION_CAMERA_ZOOM_OUT):
		adjust_distance(zoom_step)
		return

	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_RIGHT:
			if mb.pressed:
				_rmb_orbiting = true
				_set_mouse_captured(true)
			else:
				_rmb_orbiting = false
				if not _cursor_captured:
					_release_cursor()
		elif capture_cursor_on_left_click and mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			_cursor_captured = true
			_set_mouse_captured(true)
		return

	if event is InputEventKey:
		var key_evt := event as InputEventKey
		if key_evt.pressed and not key_evt.echo and key_evt.keycode == KEY_ESCAPE:
			_release_cursor()
			return

	if event is InputEventMouseMotion:
		var is_captured := DisplayServer.get_name() != "headless" and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
		if _rmb_orbiting or _cursor_captured or is_captured or Input.is_action_pressed(PlayerMovementSpec.ACTION_CAMERA_ORBIT):
			var mm := event as InputEventMouseMotion
			apply_look_delta(mm.relative.x, mm.relative.y)


func _physics_process(delta: float) -> void:
	if not _rig_active:
		return

	# Continuous keyboard (Arrow keys) / controller right-stick camera orbit
	var look_vec := Input.get_vector(
		PlayerMovementSpec.ACTION_CAMERA_LOOK_LEFT,
		PlayerMovementSpec.ACTION_CAMERA_LOOK_RIGHT,
		PlayerMovementSpec.ACTION_CAMERA_LOOK_UP,
		PlayerMovementSpec.ACTION_CAMERA_LOOK_DOWN
	)
	if not look_vec.is_zero_approx():
		var ang_rate := deg_to_rad(controller_look_speed_deg)
		_target_yaw = wrapf(_target_yaw - look_vec.x * ang_rate * delta, -PI, PI)
		_target_pitch = clampf(
			_target_pitch - look_vec.y * ang_rate * delta,
			deg_to_rad(min_pitch_deg),
			deg_to_rad(max_pitch_deg)
		)

	# Smooth angular & distance interpolation
	var rot_alpha := 1.0 - exp(-rotation_smoothing * delta)
	_current_yaw = lerp_angle(_current_yaw, _target_yaw, rot_alpha)
	_current_pitch = lerpf(_current_pitch, _target_pitch, rot_alpha)
	rotation = Vector3(_current_pitch, _current_yaw, 0.0)

	var dist_alpha := 1.0 - exp(-distance_smoothing * delta)
	_current_distance = lerpf(_current_distance, _target_distance, dist_alpha)
	if _spring_arm != null:
		_spring_arm.spring_length = _current_distance

	# Smooth vertical step/curb follow damping
	_step_y_offset = move_toward(_step_y_offset, 0.0, follow_smoothing * maxf(delta, 0.001) * 0.5)
	position = Vector3(0.0, pivot_height_m + _step_y_offset, 0.0)


func apply_look_delta(dx_px: float, dy_px: float) -> void:
	_target_yaw = wrapf(_target_yaw - dx_px * mouse_sensitivity, -PI, PI)
	_target_pitch = clampf(
		_target_pitch - dy_px * mouse_sensitivity,
		deg_to_rad(min_pitch_deg),
		deg_to_rad(max_pitch_deg)
	)


func adjust_distance(delta_m: float) -> void:
	_target_distance = clampf(_target_distance + delta_m, min_camera_distance, max_camera_distance)


func notify_step_offset(delta_y: float) -> void:
	_step_y_offset = clampf(_step_y_offset - delta_y, -0.45, 0.45)
	position.y = pivot_height_m + _step_y_offset


func reset_camera(target_yaw_rad: float = NAN) -> void:
	_target_yaw = deg_to_rad(default_yaw_deg) if is_nan(target_yaw_rad) else wrapf(target_yaw_rad, -PI, PI)
	_target_pitch = clampf(deg_to_rad(default_pitch_deg), deg_to_rad(min_pitch_deg), deg_to_rad(max_pitch_deg))
	_target_distance = clampf(camera_distance, min_camera_distance, max_camera_distance)


func reset_camera_immediate(target_yaw_rad: float = NAN) -> void:
	reset_camera(target_yaw_rad)
	_current_yaw = _target_yaw
	_current_pitch = _target_pitch
	_current_distance = _target_distance
	_step_y_offset = 0.0
	rotation = Vector3(_current_pitch, _current_yaw, 0.0)
	position = Vector3(0.0, pivot_height_m, 0.0)
	if _spring_arm != null:
		_spring_arm.spring_length = _current_distance


func set_active_rig(active: bool) -> void:
	_rig_active = active
	if _camera != null:
		_camera.current = active
	if not active:
		_release_cursor()


func is_active_rig() -> bool:
	return _rig_active


func get_camera_yaw() -> float:
	return _current_yaw


func get_camera_pitch() -> float:
	return _current_pitch


func get_target_distance() -> float:
	return _target_distance


func get_camera() -> Camera3D:
	return _camera


func get_spring_arm() -> SpringArm3D:
	return _spring_arm


func get_effective_arm_length() -> float:
	if _spring_arm == null:
		return 0.0
	return _spring_arm.get_hit_length()


func _set_mouse_captured(captured: bool) -> void:
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if captured else Input.MOUSE_MODE_VISIBLE


func _release_cursor() -> void:
	_rmb_orbiting = false
	_cursor_captured = false
	if DisplayServer.get_name() != "headless" and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
