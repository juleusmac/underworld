class_name OaklandRoadNetworkPreview
extends Node3D
## Dedicated Phase 4 Milestone 2 Oakland Road Network inspection & verification scene.
## Offline developer/QA preview ONLY — never referenced by scenes/boot/main.tscn or client_app.gd.
##
## Features:
## - Full-city Initial Playable 3D connected road network (all 59 populated 120m x 120m blocks)
## - 2D / Overhead GIS Vector Inspector showing separated layers:
##   Districts & Exclusions | 120m Block Lattice | Road Geometry | Vehicle Lanes | Pedestrian Graph | Intersections
## - 3D 1:1 Ground/Viaduct Camera Presets across Block_0_0 seams, West Oakland I-880, I-980 Overpass, & Lake Merritt

const SCENE_PLAYER := preload("res://scenes/player/player.tscn")

@onready var _camera: Camera3D = $InspectCamera3D
@onready var _blocks_root: Node3D = $CityGridBlocks
@onready var _gis_overlay: Control = $CanvasLayer/GisOverlay
@onready var _mode_label: Label = $CanvasLayer/HudBar/Row/ModeLabel

var _world_map: OaklandWorldMap
var _road_network: OaklandRoadNetwork
var _visual_builder: OaklandRoadVisualBuilder
var _collision_builder: OaklandRoadCollisionBuilder
var _player: PlayerController = null
var _view_mode: String = "2d_gis_overview"
var _screenshot_path: String = ""
var _frames_left: int = -1
var _playable_auto_walk: bool = false


func _ready() -> void:
	_world_map = OaklandWorldMap.load_default()
	_road_network = OaklandRoadNetwork.load_default()
	_visual_builder = OaklandRoadVisualBuilder.new(_road_network, _world_map)
	_collision_builder = OaklandRoadCollisionBuilder.new(_road_network, _world_map)

	_mount_all_initial_blocks()
	_mount_lake_merritt_water_surface()
	_open_block0_walls()
	if _gis_overlay != null:
		_gis_overlay.draw.connect(_on_gis_overlay_draw)
	_apply_cmd_args()
	_apply_view_mode(_view_mode)


func _open_block0_walls() -> void:
	var b0_walls := _blocks_root.get_node_or_null("Block_0_0/SharedCollision/WorldBoundaryWalls")
	if b0_walls != null:
		b0_walls.get_parent().remove_child(b0_walls)
		b0_walls.free()


func _mount_all_initial_blocks() -> void:
	if not _road_network.is_loaded():
		return
	var m2_root := Node3D.new()
	m2_root.name = "M2InitialPlayableRoadBlocks"
	_blocks_root.add_child(m2_root)
	for bc: Vector2i in _road_network.get_populated_block_coords():
		if bc == Vector2i.ZERO:
			continue
		var holder := Node3D.new()
		holder.name = "M2Block_%d_%d" % [bc.x, bc.y]
		holder.add_child(_visual_builder.build_block_visual_node(bc))
		holder.add_child(_collision_builder.build_block_collision_node(bc, true))
		m2_root.add_child(holder)


func _mount_lake_merritt_water_surface() -> void:
	if not _world_map.is_loaded():
		return
	var lm_poly: Array = (_world_map.get_lake_merritt_lagoon().get("game_geometry", {}) as Dictionary).get("polygon_world_xz", []) as Array
	if lm_poly.size() < 3:
		return
	var pts := PackedVector2Array()
	for pv: Variant in lm_poly:
		pts.append(Vector2(float((pv as Array)[0]), float((pv as Array)[1])))
	var indices := Geometry2D.triangulate_polygon(pts)
	if indices.is_empty():
		return
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i: int in range(0, indices.size(), 3):
		for idx: int in [indices[i], indices[i + 1], indices[i + 2]]:
			st.set_normal(Vector3.UP)
			st.add_vertex(Vector3(pts[idx].x, -0.35, pts[idx].y))
	var water_mesh := st.commit()
	if water_mesh != null:
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.12, 0.34, 0.48)
		mat.roughness = 0.18
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		var mi := MeshInstance3D.new()
		mi.name = "LakeMerrittWaterPolygon"
		mi.mesh = water_mesh
		mi.material_override = mat
		_blocks_root.add_child(mi)


func _apply_cmd_args() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--view="):
			_view_mode = arg.trim_prefix("--view=")
		elif arg.begins_with("--screenshot="):
			_screenshot_path = arg.trim_prefix("--screenshot=")
			_frames_left = 42 if _view_mode == "3d_playable_seam" else 4


func _process(_delta: float) -> void:
	if _playable_auto_walk and _player != null:
		Input.action_press("move_forward")
		Input.action_press("sprint")
	if _frames_left > 0:
		_frames_left -= 1
		if _frames_left == 0 and not _screenshot_path.is_empty():
			if _playable_auto_walk:
				Input.action_release("sprint")
				Input.action_release("move_forward")
				_playable_auto_walk = false
			var img := get_viewport().get_texture().get_image()
			if img != null:
				img.save_png(_screenshot_path)
			get_tree().quit(0)


func _ensure_playable_character() -> void:
	if _player != null and is_instance_valid(_player):
		return
	_player = SCENE_PLAYER.instantiate() as PlayerController
	_player.name = "PreviewPlayableCitizen"
	if _road_network.is_loaded():
		var wb := _road_network.get_walkable_world_bounds()
		_player.set_walkable_bounds(wb["min"] as Vector3, wb["max"] as Vector3)
	add_child(_player)


func set_view_mode(mode: String) -> void:
	_view_mode = mode
	_apply_view_mode(_view_mode)


func _apply_view_mode(mode: String) -> void:
	var is_2d := (mode == "2d_gis_overview")
	var is_playable := (mode == "3d_playable_seam")
	if _gis_overlay != null:
		_gis_overlay.visible = is_2d
		if is_2d:
			_gis_overlay.queue_redraw()
	if _player != null and not is_playable:
		_playable_auto_walk = false
		_player.set_controls_enabled(false)
		_player.visible = false
	if not is_playable:
		_camera.current = true
	match mode:
		"2d_gis_overview":
			_camera.position = Vector3(-40.0, 750.0, 20.0)
			_camera.look_at(Vector3(-40.0, 0.0, -40.0), Vector3.FORWARD)
			_mode_label.text = "2D GIS Overview | EPSG:26943 -> GRS80 ENU | 9 Initial Playable Districts (Downtown <-> West Oakland <-> Lake Merritt)"
		"3d_playable_seam":
			_ensure_playable_character()
			_player.visible = true
			_player.set_controls_enabled(true)
			_camera.current = false
			if _player.get_camera_rig() != null and _player.get_camera_rig().get_camera() != null:
				_player.get_camera_rig().get_camera().current = true
			_player.teleport_to_spawn(Vector3(0.0, 0.1, -56.0), 0.0)
			if not _screenshot_path.is_empty():
				_playable_auto_walk = true
			_mode_label.text = "Playable Third-Person Mode | Crossing Block_0_0 North Portal (z=-60m) -> Downtown Broadway | Keys 1-6"
		"3d_block0_seam":
			_camera.position = Vector3(0.0, 5.2, -18.0)
			_camera.look_at(Vector3(0.0, 1.2, -130.0), Vector3.UP)
			_mode_label.text = "3D Seamless Boundary | Block_0_0 North Portal (1929 Game St -> Downtown Broadway / 17th St)"
		"3d_i980_overpass":
			_camera.position = Vector3(-118.0, 12.0, 32.0)
			_camera.look_at(Vector3(-185.0, 3.0, 0.0), Vector3.UP)
			_mode_label.text = "3D Grade Separation | 14th St Arterial Passing Cleanly Beneath Elevated I-980 Viaduct (+6.0m)"
		"3d_west_oakland_7th":
			_camera.position = Vector3(-395.0, 18.0, 155.0)
			_camera.look_at(Vector3(-455.0, 2.0, 100.0), Vector3.UP)
			_mode_label.text = "3D West Oakland | 7th St & Mandela Pkwy (West Oakland BART) + I-880 Elevated Corridor"
		"3d_lake_merritt":
			_camera.position = Vector3(210.0, 42.0, 255.0)
			_camera.look_at(Vector3(360.0, 0.0, 15.0), Vector3.UP)
			_mode_label.text = "3D Lake Merritt | 12th St Channel Bridge, Lakeshore Ave & Grand Ave Loop (Water & Piedmont Excluded)"
		_:
			_camera.position = Vector3(0.0, 22.0, -30.0)
			_camera.look_at(Vector3(0.0, 0.0, -90.0), Vector3.UP)
			_mode_label.text = "3D View (%s)" % mode


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var ke := event as InputEventKey
		if ke.keycode == KEY_1:
			set_view_mode("2d_gis_overview")
		elif ke.keycode == KEY_2:
			set_view_mode("3d_block0_seam")
		elif ke.keycode == KEY_3:
			set_view_mode("3d_i980_overpass")
		elif ke.keycode == KEY_4:
			set_view_mode("3d_west_oakland_7th")
		elif ke.keycode == KEY_5:
			set_view_mode("3d_lake_merritt")
		elif ke.keycode == KEY_6:
			set_view_mode("3d_playable_seam")


func _on_gis_overlay_draw() -> void:
	if not _road_network.is_loaded() or not _world_map.is_loaded():
		return
	var sz := _gis_overlay.size
	_gis_overlay.draw_rect(Rect2(Vector2.ZERO, sz), Color(0.055, 0.068, 0.088, 0.96))

	# Viewport mapping covering Initial Playable Region + Piedmont (x in [-720..+1190], z in [-730..+500])
	var world_min := Vector2(-720.0, -700.0)
	var world_max := Vector2(1170.0, 490.0)
	var span := world_max - world_min
	var pad := Vector2(48.0, 74.0)
	var avail := sz - pad * 2.0
	var scale_px := minf(avail.x / span.x, avail.y / span.y)
	var offset := pad + (avail - span * scale_px) * 0.5

	var to_screen := func(wx: float, wz: float) -> Vector2:
		return offset + Vector2(wx - world_min.x, wz - world_min.y) * scale_px

	# 1. Draw 120m x 120m canonical modular grid lines & highlight populated M2 blocks
	for bx: int in range(-6, 8):
		var x_l := float(bx) * 120.0 - 60.0
		_gis_overlay.draw_line(to_screen.call(x_l, world_min.y), to_screen.call(x_l, world_max.y), Color(1, 1, 1, 0.08), 1.0)
	for bz: int in range(-5, 5):
		var z_l := float(bz) * 120.0 - 60.0
		_gis_overlay.draw_line(to_screen.call(world_min.x, z_l), to_screen.call(world_max.x, z_l), Color(1, 1, 1, 0.08), 1.0)

	for bc: Vector2i in _road_network.get_populated_block_coords():
		var c := OaklandGeoProjection.block_coords_to_world_center(bc)
		var p_tl: Vector2 = to_screen.call(c.x - 60.0, c.z - 60.0)
		var p_br: Vector2 = to_screen.call(c.x + 60.0, c.z + 60.0)
		var col := Color(0.25, 0.52, 0.85, 0.14) if bc == Vector2i.ZERO else Color(0.22, 0.34, 0.45, 0.09)
		_gis_overlay.draw_rect(Rect2(p_tl, p_br - p_tl), col, true)
		_gis_overlay.draw_rect(Rect2(p_tl, p_br - p_tl), Color(0.55, 0.72, 0.90, 0.25), false, 1.0)

	# 2. Draw 9 Initial Playable district polygons + Lake Merritt water + Piedmont exclusion
	for did: Variant in _road_network.get_initial_playable_districts_covered():
		var nb := _world_map.get_registry().get_neighborhood(String(did))
		var poly_arr: Array = (nb.get("game_geometry", {}) as Dictionary).get("polygon_world_xz", []) as Array
		var pts := PackedVector2Array()
		for pv: Variant in poly_arr:
			pts.append(to_screen.call(float((pv as Array)[0]), float((pv as Array)[1])))
		if pts.size() >= 3:
			_gis_overlay.draw_colored_polygon(pts, Color(0.16, 0.23, 0.20, 0.32))
			pts.append(pts[0])
			_gis_overlay.draw_polyline(pts, Color(0.42, 0.64, 0.56, 0.75), 1.5)

	var lm_poly: Array = (_world_map.get_lake_merritt_lagoon().get("game_geometry", {}) as Dictionary).get("polygon_world_xz", []) as Array
	var lm_pts := PackedVector2Array()
	for pv: Variant in lm_poly:
		lm_pts.append(to_screen.call(float((pv as Array)[0]), float((pv as Array)[1])))
	if lm_pts.size() >= 3:
		_gis_overlay.draw_colored_polygon(lm_pts, Color(0.11, 0.35, 0.56, 0.85))
		lm_pts.append(lm_pts[0])
		_gis_overlay.draw_polyline(lm_pts, Color(0.45, 0.76, 0.98, 1.0), 2.0)

	var pied_poly: Array = (_world_map.get_piedmont_enclave().get("game_geometry", {}) as Dictionary).get("polygon_world_xz", []) as Array
	var pied_pts := PackedVector2Array()
	for pv: Variant in pied_poly:
		pied_pts.append(to_screen.call(float((pv as Array)[0]), float((pv as Array)[1])))
	if pied_pts.size() >= 3:
		_gis_overlay.draw_colored_polygon(pied_pts, Color(0.45, 0.20, 0.20, 0.55))
		pied_pts.append(pied_pts[0])
		_gis_overlay.draw_polyline(pied_pts, Color(0.85, 0.42, 0.42, 0.9), 2.0)

	# 3. Road Geometry Centerlines (color-coded by road class)
	for seg_var: Variant in _road_network.get_segments():
		var seg: Dictionary = seg_var as Dictionary
		var pts: Array = (seg["game_geometry"] as Dictionary)["centerline_world_pos"] as Array
		var p0: Vector2 = to_screen.call(float((pts[0] as Array)[0]), float((pts[0] as Array)[2]))
		var p1: Vector2 = to_screen.call(float((pts[1] as Array)[0]), float((pts[1] as Array)[2]))
		var rc := String(seg.get("road_class", ""))
		var col := Color(0.55, 0.75, 0.96, 0.9)
		var width_px := 4.5
		if rc == "freeway":
			col = Color(0.98, 0.62, 0.18, 0.95)
			width_px = 6.0
		elif rc == "ramp":
			col = Color(0.95, 0.82, 0.25, 0.95)
			width_px = 3.0
		elif rc == "local_connector":
			col = Color(0.82, 0.92, 0.98, 0.95)
			width_px = 3.5
		_gis_overlay.draw_line(p0, p1, col, width_px)

	# 4. Separate Pedestrian Navigation Graph overlay (sidewalks & crosswalks in emerald green)
	for pe_var: Variant in _road_network.get_pedestrian_edges():
		var pe: Dictionary = pe_var as Dictionary
		var nu := _road_network.get_pedestrian_node(String(pe.get("from_node", "")))
		var nv := _road_network.get_pedestrian_node(String(pe.get("to_node", "")))
		if nu.is_empty() or nv.is_empty():
			continue
		var wpu: Array = nu["world_pos"] as Array
		var wpv: Array = nv["world_pos"] as Array
		_gis_overlay.draw_line(
			to_screen.call(float(wpu[0]), float(wpu[2])),
			to_screen.call(float(wpv[0]), float(wpv[2])),
			Color(0.28, 0.92, 0.48, 0.85),
			1.4
		)

	# 5. Intersections & Prototype Block_0_0 Origin marker
	for ix_var: Variant in _road_network.get_intersections():
		var ix: Dictionary = ix_var as Dictionary
		var wp: Array = (ix["game_geometry"] as Dictionary)["world_pos"] as Array
		var sp: Vector2 = to_screen.call(float(wp[0]), float(wp[2]))
		var c := Color(0.98, 0.98, 1.0) if int(ix.get("grade_level", 0)) == 0 else Color(1.0, 0.45, 0.15)
		_gis_overlay.draw_circle(sp, 3.2, c)

	var o_sp: Vector2 = to_screen.call(0.0, 0.0)
	_gis_overlay.draw_circle(o_sp, 5.5, Color(0.20, 0.90, 1.0))

	# Legend Box (bottom-left)
	var font := ThemeDB.fallback_font
	var leg_rect := Rect2(Vector2(18.0, sz.y - 178.0), Vector2(465.0, 158.0))
	_gis_overlay.draw_rect(leg_rect, Color(0.04, 0.05, 0.07, 0.90), true)
	_gis_overlay.draw_rect(leg_rect, Color(0.45, 0.60, 0.78, 0.6), false, 1.0)
	var leg_lines: Array[Array] = [
		["OAKLAND M2 ROAD NETWORK (EPSG:26943 -> GRS80 ENU | 0.25x Macro, 1:1 Streets)", Color(0.92, 0.96, 1.0)],
		["Orange (6m Viaduct): I-880 / I-980 / I-580 Freeways & Ramps (Vehicle-Only)", Color(0.98, 0.62, 0.18)],
		["Blue / White: Major Surface Arterials & Block_0_0 Connectors (1:1 120m Blocks)", Color(0.55, 0.78, 0.98)],
		["Emerald Green: Separated Pedestrian Sidewalks & Crosswalk Nav Graph", Color(0.28, 0.92, 0.48)],
		["Blue Basin = Lake Merritt Exclusion | Red Tint = Piedmont Enclave | Keys 1-5: Views", Color(0.75, 0.84, 0.92)]
	]
	for i: int in range(leg_lines.size()):
		_gis_overlay.draw_string(font, Vector2(leg_rect.position.x + 12.0, leg_rect.position.y + 26.0 + float(i) * 26.0), String(leg_lines[i][0]), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, leg_lines[i][1] as Color)
