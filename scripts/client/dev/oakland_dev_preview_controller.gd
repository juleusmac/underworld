class_name OaklandDevPreviewController
extends Node3D
## Offline development-preview coordinator for testing the third-person Player controller
## inside the 120m x 120m Oakland city block without affecting official online entry (main.tscn).

var _player: PlayerController
var _freecam: OaklandDevPreviewCamera
var _help_label: Label
var _vctrl: Node
var _freecam_active: bool = false
var _screenshot_path: String = ""
var _frames_left: int = -1


func _ready() -> void:
	_player = get_node_or_null("Player") as PlayerController
	_freecam = get_node_or_null("DevPreviewCamera") as OaklandDevPreviewCamera
	_help_label = get_node_or_null("DevPreviewBanner/OverlayCard/HelpText") as Label
	_vctrl = get_node_or_null("OaklandWorld/M3VisualController")

	var spawn_pos := OaklandBlockSpec.DEFAULT_SPAWN_POS
	var spawn_marker := get_node_or_null("OaklandWorld/CityGridBlocks/Block_0_0/DesignSocketsAndSpawns/DefaultSpawn") as Marker3D
	if spawn_marker != null:
		spawn_pos = spawn_marker.global_position

	if _player != null:
		_player.teleport_to_spawn(spawn_pos, 0.0)

	_apply_mode(false)
	_apply_cmdline_preview_args()


func _apply_cmdline_preview_args() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		return
	var cam_mode := ""
	for arg: String in args:
		if arg.begins_with("--time=") and _vctrl != null and _vctrl.has_method("set_time_of_day"):
			_vctrl.call("set_time_of_day", arg.trim_prefix("--time="))
		elif arg.begins_with("--cam="):
			cam_mode = arg.trim_prefix("--cam=")
		elif arg.begins_with("--screenshot="):
			_screenshot_path = arg.trim_prefix("--screenshot=")
			_frames_left = 6
		elif arg == "--hide-hud":
			var banner := get_node_or_null("DevPreviewBanner") as CanvasLayer
			if banner != null:
				banner.visible = false
	if not cam_mode.is_empty():
		_apply_camera_preset(cam_mode)


func _apply_camera_preset(cam_mode: String) -> void:
	if cam_mode == "player_tps" and _player != null:
		_apply_mode(false)
		_player.teleport_to_spawn(Vector3(-3.2, 0.05, 22.0), 0.0)
		return
	if _freecam == null:
		return
	_apply_mode(true)
	match cam_mode:
		"overview":
			_freecam.position = Vector3(-42.0, 32.0, 48.0)
			_freecam.look_at(Vector3(0.0, 4.0, 0.0), Vector3.UP)
		"street":
			_freecam.position = Vector3(-3.2, 2.2, 24.0)
			_freecam.look_at(Vector3(-6.0, 4.2, -16.0), Vector3.UP)
		"closeup_facade":
			_freecam.position = Vector3(-5.0, 3.0, 31.5)
			_freecam.look_at(Vector3(-12.5, 4.2, 35.5), Vector3.UP)
		"closeup_intersection":
			_freecam.position = Vector3(-8.5, 2.6, 13.5)
			_freecam.look_at(Vector3(2.0, 1.2, -4.0), Vector3.UP)
		"aerial_north":
			_freecam.position = Vector3(38.0, 26.0, -48.0)
			_freecam.look_at(Vector3(0.0, 3.5, 0.0), Vector3.UP)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var key_evt := event as InputEventKey
		if key_evt.pressed and not key_evt.echo:
			if key_evt.keycode == KEY_F2:
				_apply_mode(not _freecam_active)
			elif key_evt.keycode == KEY_T and _vctrl != null and _vctrl.has_method("toggle_time_of_day"):
				_vctrl.call("toggle_time_of_day")
				_refresh_banner()
			elif key_evt.keycode == KEY_F5 and _player != null:
				var spawn_pos := OaklandBlockSpec.DEFAULT_SPAWN_POS
				var spawn_marker := get_node_or_null("OaklandWorld/CityGridBlocks/Block_0_0/DesignSocketsAndSpawns/DefaultSpawn") as Marker3D
				if spawn_marker != null:
					spawn_pos = spawn_marker.global_position
				_player.teleport_to_spawn(spawn_pos, 0.0)


func _process(_delta: float) -> void:
	_refresh_banner()
	if _frames_left > 0:
		_frames_left -= 1
		if _frames_left == 0 and not _screenshot_path.is_empty():
			var img := get_viewport().get_texture().get_image()
			if img != null:
				img.save_png(_screenshot_path)
			get_tree().quit(0)


func _apply_mode(use_freecam: bool) -> void:
	_freecam_active = use_freecam
	if _player != null:
		_player.set_controls_enabled(not use_freecam)
	if _freecam != null:
		_freecam.current = use_freecam
		if not use_freecam and DisplayServer.get_name() != "headless" and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_refresh_banner()


func _refresh_banner() -> void:
	if _help_label == null:
		return
	if _freecam_active:
		_help_label.text = (
			"OFFLINE DEV PREVIEW — FREE-CAM INSPECTOR (F2: Back to Third-Person Player)\n"
			+ "WASD: Move | Q/E: Down/Up | RMB Drag: Look | Shift: Fast | R: Reset"
		)
		return
	var pos := _player.global_position if _player != null else Vector3.ZERO
	var spd := _player.get_horizontal_speed() if _player != null else 0.0
	var grounded := "FLOOR" if (_player != null and _player.is_on_floor()) else "AIR"
	var sprint_txt := " | SPRINT" if (_player != null and _player.is_sprinting()) else ""
	_help_label.text = (
		"OFFLINE DEV PREVIEW — 1929 GAME ST. (M3 THIRD-PERSON PLAYER) | Pos: (%.2f, %.2f, %.2f) | %.1f m/s | %s%s\n"
		+ "WASD / Stick: Move | Shift / L3: Sprint | Space / A: Jump | Left-Click or Hold RMB + Mouse / Arrows: Look\n"
		+ "Mouse Wheel: Camera Distance | R / R3: Reset Camera | Esc: Release Cursor | F2: Free-Cam | F5: Respawn"
	) % [pos.x, pos.y, pos.z, spd, grounded, sprint_txt]
