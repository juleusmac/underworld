extends Node3D

@export var default_preset: String = "combined"

var _cam: Camera3D
var _target := Vector3(-1520.0, -6.0, -320.0)
var _yaw := 0.0
var _pitch := -0.78
var _distance := 820.0
var _dragging := false

func _ready() -> void:
	_cam = get_node_or_null("Camera3D") as Camera3D
	if _cam != null:
		_cam.current = true
		_apply_preset(default_preset)

func _apply_preset(preset: String) -> void:
	if preset == "acorn":
		_set_camera(Vector3(-1276.0, -5.0, -97.0), 0.22, -0.62, 340.0)
	elif preset == "cypress_village":
		_set_camera(Vector3(-1725.0, -6.5, -420.0), -0.20, -0.62, 430.0)
	elif preset == "mandela":
		_set_camera(Vector3(-1815.0, -6.8, -460.0), -0.18, -0.40, 340.0)
	elif preset == "acorn_street":
		_set_camera(Vector3(-1310.0, -3.0, -105.0), 0.65, -0.18, 95.0)
	elif preset == "cypress_street":
		_set_camera(Vector3(-1745.0, -4.5, -485.0), -0.45, -0.18, 110.0)
	else:
		_set_camera(Vector3(-1535.0, -6.0, -315.0), 0.05, -0.72, 860.0)

func _unhandled_input(event: InputEvent) -> void:
	if _cam == null:
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT or mb.button_index == MOUSE_BUTTON_RIGHT:
			_dragging = mb.pressed
		elif mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			_distance = clampf(_distance * 0.88, 35.0, 1800.0)
			_sync_cam()
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			_distance = clampf(_distance * 1.14, 35.0, 1800.0)
			_sync_cam()
	elif event is InputEventMouseMotion and _dragging:
		var mm := event as InputEventMouseMotion
		_yaw -= mm.relative.x * 0.005
		_pitch = clampf(_pitch - mm.relative.y * 0.005, -1.48, -0.08)
		_sync_cam()
	elif event is InputEventKey and event.pressed and not event.echo:
		var k := (event as InputEventKey).keycode
		if k == KEY_1 or k == KEY_R:
			_apply_preset("combined")
		elif k == KEY_2:
			_apply_preset("acorn")
		elif k == KEY_3:
			_apply_preset("cypress_village")
		elif k == KEY_4:
			_apply_preset("mandela")
		elif k == KEY_5:
			_apply_preset("acorn_street")
		elif k == KEY_6:
			_apply_preset("cypress_street")

func _set_camera(target: Vector3, yaw: float, pitch: float, distance: float) -> void:
	_target = target
	_yaw = yaw
	_pitch = pitch
	_distance = distance
	_sync_cam()

func _sync_cam() -> void:
	var cos_p := cos(_pitch)
	var offset := Vector3(
		sin(_yaw) * cos_p * _distance,
		-sin(_pitch) * _distance,
		cos(_yaw) * cos_p * _distance
	)
	_cam.look_at_from_position(_target + offset, _target, Vector3.UP)
