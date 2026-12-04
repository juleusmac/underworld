class_name OaklandDevPreviewController
extends Node3D
## Offline development-preview coordinator for testing the third-person Player controller
## inside the 120m x 120m Oakland city block without affecting official online entry (main.tscn).

var _player: PlayerController
var _freecam: OaklandDevPreviewCamera
var _help_label: Label
var _freecam_active: bool = false


func _ready() -> void:
	_player = get_node_or_null("Player") as PlayerController
	_freecam = get_node_or_null("DevPreviewCamera") as OaklandDevPreviewCamera
	_help_label = get_node_or_null("DevPreviewBanner/OverlayCard/HelpText") as Label

	var spawn_pos := OaklandBlockSpec.DEFAULT_SPAWN_POS
	var spawn_marker := get_node_or_null("OaklandWorld/CityGridBlocks/Block_0_0/DesignSocketsAndSpawns/DefaultSpawn") as Marker3D
	if spawn_marker != null:
		spawn_pos = spawn_marker.global_position

	if _player != null:
		_player.teleport_to_spawn(spawn_pos, 0.0)

	_apply_mode(false)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var key_evt := event as InputEventKey
		if key_evt.pressed and not key_evt.echo:
			if key_evt.keycode == KEY_F2:
				_apply_mode(not _freecam_active)
			elif key_evt.keycode == KEY_F5 and _player != null:
				var spawn_pos := OaklandBlockSpec.DEFAULT_SPAWN_POS
				var spawn_marker := get_node_or_null("OaklandWorld/CityGridBlocks/Block_0_0/DesignSocketsAndSpawns/DefaultSpawn") as Marker3D
				if spawn_marker != null:
					spawn_pos = spawn_marker.global_position
				_player.teleport_to_spawn(spawn_pos, 0.0)


func _process(_delta: float) -> void:
	_refresh_banner()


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
