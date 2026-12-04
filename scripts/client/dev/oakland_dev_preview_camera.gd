class_name OaklandDevPreviewCamera
extends Camera3D

## Offline development-only fly/walkthrough camera for exploring the
## 1929 GAME ST. — THE UNDERWORLD Milestone 2 Oakland 3D block.
## Uses direct KEY_* polling so Milestone 3 player input mappings are not added early.

@export var move_speed: float = 12.0
@export var sprint_multiplier: float = 2.2
@export var mouse_sensitivity: float = 0.0028
@export var min_elevation_y: float = 0.6
@export var max_elevation_y: float = 80.0

var _initial_transform: Transform3D
var _yaw: float = 0.0
var _pitch: float = 0.0
var _looking: bool = false


func _ready() -> void:
	_initial_transform = transform
	_sync_angles_from_rotation()


func _exit_tree() -> void:
	_release_mouse_look()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		_release_mouse_look()


func _unhandled_input(event: InputEvent) -> void:
	if not current:
		return
	if event is InputEventMouseButton:
		var mouse_btn: InputEventMouseButton = event as InputEventMouseButton
		if mouse_btn.button_index == MOUSE_BUTTON_RIGHT:
			if mouse_btn.pressed:
				_looking = true
				if DisplayServer.get_name() != "headless":
					Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			else:
				_release_mouse_look()
	elif event is InputEventMouseMotion and _looking:
		var motion: InputEventMouseMotion = event as InputEventMouseMotion
		_yaw -= motion.relative.x * mouse_sensitivity
		_pitch = clampf(
			_pitch - motion.relative.y * mouse_sensitivity,
			deg_to_rad(-85.0),
			deg_to_rad(85.0)
		)
		rotation = Vector3(_pitch, _yaw, 0.0)
	elif event is InputEventKey:
		var key_evt: InputEventKey = event as InputEventKey
		if key_evt.pressed and not key_evt.echo:
			if key_evt.keycode == KEY_R:
				reset_camera()
			elif key_evt.keycode == KEY_ESCAPE:
				_release_mouse_look()


func _process(delta: float) -> void:
	if not current:
		return
	var move_input := Vector3.ZERO
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		move_input.z -= 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		move_input.z += 1.0
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		move_input.x -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		move_input.x += 1.0
	if Input.is_key_pressed(KEY_E) or Input.is_key_pressed(KEY_SPACE):
		move_input.y += 1.0
	if Input.is_key_pressed(KEY_Q) or Input.is_key_pressed(KEY_CTRL):
		move_input.y -= 1.0

	if move_input.is_zero_approx():
		return

	var horizontal_basis := Basis(Vector3.UP, _yaw)
	var world_dir := (horizontal_basis * Vector3(move_input.x, 0.0, move_input.z))
	world_dir.y += move_input.y
	if not world_dir.is_zero_approx():
		world_dir = world_dir.normalized()

	var speed := move_speed
	if Input.is_key_pressed(KEY_SHIFT):
		speed *= sprint_multiplier

	global_position += world_dir * speed * delta
	global_position.y = clampf(global_position.y, min_elevation_y, max_elevation_y)


func reset_camera() -> void:
	transform = _initial_transform
	_sync_angles_from_rotation()


func _sync_angles_from_rotation() -> void:
	_yaw = rotation.y
	_pitch = clampf(rotation.x, deg_to_rad(-85.0), deg_to_rad(85.0))


func _release_mouse_look() -> void:
	_looking = false
	if DisplayServer.get_name() != "headless" and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
