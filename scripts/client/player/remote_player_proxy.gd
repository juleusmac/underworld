class_name RemotePlayerProxy
extends Node3D
## Visual-only replicated remote player representation inside OnlineCityWorld.
## Renders the separated VisualRoot silhouette with overhead name Label3D and buffered interpolation.

const INTERP_DELAY_MS: int = 100
const MAX_BUFFER_SIZE: int = 24

var entity_id: int = 0
var display_name: String = "Citizen"

var _visual_rig: PlayerVisualRig = null
var _name_label: Label3D = null
var _snapshots: Array[Dictionary] = [] # sorted ascending by rx_ms

var _cur_vel: Vector3 = Vector3.ZERO
var _cur_yaw: float = 0.0
var _cur_grounded: bool = true
var _cur_sprinting: bool = false


func setup(p_entity_id: int, p_name: String, initial_pos: Vector3, initial_yaw: float) -> void:
	entity_id = p_entity_id
	display_name = p_name
	name = "RemotePlayer_%d" % entity_id
	position = initial_pos
	_cur_yaw = initial_yaw

	# Reuse only VisualRoot subtree from player.tscn (zero extra CharacterBody3D/Camera3D nodes)
	var p_packed := load("res://scenes/player/player.tscn") as PackedScene
	if p_packed != null:
		var temp_player := p_packed.instantiate()
		var vr := temp_player.get_node_or_null("VisualRoot") as PlayerVisualRig
		if vr != null:
			temp_player.remove_child(vr)
			vr.owner = null
			add_child(vr)
			_visual_rig = vr
			_visual_rig.rotation.y = initial_yaw
		temp_player.free()

	_name_label = Label3D.new()
	_name_label.name = "NameTag"
	_name_label.text = display_name
	_name_label.position = Vector3(0.0, 2.08, 0.0)
	_name_label.font_size = 34
	_name_label.pixel_size = 0.0055
	_name_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_name_label.modulate = Color(0.95, 0.90, 0.78)
	_name_label.outline_size = 6
	add_child(_name_label)

	var now_ms := Time.get_ticks_msec()
	_snapshots.append({
		"rx_ms": now_ms,
		"server_tick": 0,
		"pos": initial_pos,
		"vel": Vector3.ZERO,
		"yaw": initial_yaw,
		"flags": SimProtocol.STATE_GROUNDED
	})


func push_snapshot(st: Dictionary, rx_ms: int = -1) -> void:
	var ms := rx_ms if rx_ms >= 0 else Time.get_ticks_msec()
	var entry := {
		"rx_ms": ms,
		"server_tick": int(st.get("server_tick", 0)),
		"pos": st.get("pos", position),
		"vel": st.get("vel", Vector3.ZERO),
		"yaw": float(st.get("yaw", _cur_yaw)),
		"flags": int(st.get("flags", SimProtocol.STATE_GROUNDED))
	}
	_snapshots.append(entry)
	while _snapshots.size() > MAX_BUFFER_SIZE:
		_snapshots.pop_front()


func _process(delta: float) -> void:
	if _snapshots.is_empty():
		return
	var render_ms := Time.get_ticks_msec() - INTERP_DELAY_MS

	# Prune older brackets strictly behind current render sample while keeping at least 1 anchor
	while _snapshots.size() >= 2 and int(_snapshots[1]["rx_ms"]) <= render_ms:
		_snapshots.pop_front()

	if _snapshots.size() >= 2 and int(_snapshots[0]["rx_ms"]) <= render_ms and render_ms <= int(_snapshots[1]["rx_ms"]):
		var a: Dictionary = _snapshots[0]
		var b: Dictionary = _snapshots[1]
		var span := maxf(1.0, float(int(b["rx_ms"]) - int(a["rx_ms"])))
		var t := clampf(float(render_ms - int(a["rx_ms"])) / span, 0.0, 1.0)
		position = (a["pos"] as Vector3).lerp(b["pos"] as Vector3, t)
		_cur_vel = (a["vel"] as Vector3).lerp(b["vel"] as Vector3, t)
		_cur_yaw = lerp_angle(float(a["yaw"]), float(b["yaw"]), t)
		var fb := int(b["flags"])
		_cur_grounded = (fb & SimProtocol.STATE_GROUNDED) != 0
		_cur_sprinting = (fb & SimProtocol.STATE_SPRINTING) != 0
	else:
		var latest: Dictionary = _snapshots[_snapshots.size() - 1]
		var alpha := 1.0 - exp(-16.0 * maxf(delta, 0.001))
		position = position.lerp(latest["pos"] as Vector3, alpha)
		_cur_vel = _cur_vel.lerp(latest["vel"] as Vector3, alpha)
		_cur_yaw = lerp_angle(_cur_yaw, float(latest["yaw"]), alpha)
		var lf := int(latest["flags"])
		_cur_grounded = (lf & SimProtocol.STATE_GROUNDED) != 0
		_cur_sprinting = (lf & SimProtocol.STATE_SPRINTING) != 0

	if _visual_rig != null:
		_visual_rig.rotation.y = _cur_yaw
		var spd_xz := Vector2(_cur_vel.x, _cur_vel.z).length()
		_visual_rig.update_locomotion(
			spd_xz,
			PlayerMovementSpec.WALK_SPEED,
			PlayerMovementSpec.SPRINT_SPEED,
			_cur_vel.y,
			_cur_grounded,
			_cur_sprinting,
			delta
		)
