extends Node3D

@export var orbit_speed: float = 0.006
@export var zoom_speed: float = 3.0
@export var min_distance: float = 12.0
@export var max_distance: float = 95.0

var _cam: Camera3D
var _target := Vector3(0.0, 7.5, 0.0)
var _yaw := 0.08
var _pitch := -0.165
var _distance := 55.0
var _dragging := false

func _ready() -> void:
	_cam = get_node_or_null("Camera3D") as Camera3D
	if _cam != null:
		_cam.current = true
		_sync_camera_from_orbit()

func _unhandled_input(event: InputEvent) -> void:
	if _cam == null:
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT or mb.button_index == MOUSE_BUTTON_RIGHT:
			_dragging = mb.pressed
		elif mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			_distance = clampf(_distance - zoom_speed, min_distance, max_distance)
			_sync_camera_from_orbit()
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			_distance = clampf(_distance + zoom_speed, min_distance, max_distance)
			_sync_camera_from_orbit()
	elif event is InputEventMouseMotion and _dragging:
		var mm := event as InputEventMouseMotion
		_yaw -= mm.relative.x * orbit_speed
		_pitch = clampf(_pitch - mm.relative.y * orbit_speed, -1.15, -0.04)
		_sync_camera_from_orbit()
	elif event is InputEventKey and event.pressed and not event.echo:
		var key := (event as InputEventKey).keycode
		if key == KEY_1 or key == KEY_R:
			_set_preset(Vector3(0.0, 7.5, 0.0), 0.08, -0.165, 55.0)
		elif key == KEY_2:
			_set_preset(Vector3(-19.5, 9.5, 0.0), 0.42, -0.18, 28.0)
		elif key == KEY_3:
			_set_preset(Vector3(0.0, 4.6, 0.0), 0.35, -0.16, 18.0)
		elif key == KEY_4:
			_set_preset(Vector3(19.5, 8.0, 0.0), -0.42, -0.18, 26.0)

func _set_preset(target: Vector3, yaw: float, pitch: float, distance: float) -> void:
	_target = target
	_yaw = yaw
	_pitch = pitch
	_distance = distance
	_sync_camera_from_orbit()

func _sync_camera_from_orbit() -> void:
	var cos_p := cos(_pitch)
	var offset := Vector3(
		sin(_yaw) * cos_p * _distance,
		-sin(_pitch) * _distance,
		cos(_yaw) * cos_p * _distance
	)
	_cam.look_at_from_position(_target + offset, _target, Vector3.UP)
