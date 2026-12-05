class_name OaklandGeoMapPreview
extends Control
## Standalone offline/dev geographic blueprint visualizer for Phase 4 Milestone 1.
## Renders the separated Oakland geographic layers (Municipal Boundary, Piedmont Enclave,
## Lake Merritt Hydrography, Game Neighborhood Registry, Initial Playable Boundary,
## Major Corridors, Official Landmarks, and Block_0_0 Prototype Anchor) in gl_compatibility.

@export var view_mode: String = "full_city" # "full_city", "initial_playable", "nw_coverage", "temescal_boundary", or "origin_block_0_0"

var _world_map: OaklandWorldMap = null
var _font: Font = null


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_world_map = OaklandWorldMap.load_default()
	_font = ThemeDB.fallback_font
	queue_redraw()


func set_view_mode(mode: String) -> void:
	view_mode = mode
	queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var k := event as InputEventKey
		if k.keycode == KEY_1:
			set_view_mode("full_city")
		elif k.keycode == KEY_2:
			set_view_mode("initial_playable")
		elif k.keycode == KEY_3:
			set_view_mode("nw_coverage")
		elif k.keycode == KEY_4:
			set_view_mode("temescal_boundary")
		elif k.keycode == KEY_5:
			set_view_mode("origin_block_0_0")


func _get_viewport_world_bounds() -> Rect2:
	if view_mode == "initial_playable":
		# Focus tightly on West Oakland <-> Downtown <-> Lake Merritt <-> Jack London
		return Rect2(Vector2(-820.0, -470.0), Vector2(1580.0, 920.0))
	elif view_mode == "nw_coverage":
		# Close-up on fixed NW Port of Oakland / West Oakland Prescott & Acorn / Emeryville border
		return Rect2(Vector2(-1080.0, -780.0), Vector2(1050.0, 760.0))
	elif view_mode == "temescal_boundary":
		# Close-up on fixed Temescal / Hoover-Foster / Acorn / Emeryville outer border
		return Rect2(Vector2(-620.0, -1350.0), Vector2(1080.0, 920.0))
	elif view_mode == "origin_block_0_0":
		# Close-up on Downtown Civic Core origin (Candidate A) & 120m Block_0_0 lattice sockets
		return Rect2(Vector2(-260.0, -210.0), Vector2(520.0, 420.0))
	# Full city footprint + small padding for scale bar & legend
	return Rect2(Vector2(-2350.0, -2550.0), Vector2(5400.0, 5600.0))


func _world_to_screen(wx: float, wz: float, world_rect: Rect2, draw_rect: Rect2) -> Vector2:
	var scale_x := draw_rect.size.x / world_rect.size.x
	var scale_y := draw_rect.size.y / world_rect.size.y
	var uniform_scale := minf(scale_x, scale_y)
	var rendered_w := world_rect.size.x * uniform_scale
	var rendered_h := world_rect.size.y * uniform_scale
	var offset_x := draw_rect.position.x + (draw_rect.size.x - rendered_w) * 0.5
	var offset_y := draw_rect.position.y + (draw_rect.size.y - rendered_h) * 0.5
	var sx := offset_x + (wx - world_rect.position.x) * uniform_scale
	var sy := offset_y + (wz - world_rect.position.y) * uniform_scale
	return Vector2(sx, sy)


func _to_screen_poly(pts_xz: Array, world_rect: Rect2, draw_rect: Rect2) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p: Variant in pts_xz:
		var arr: Array = p as Array
		out.append(_world_to_screen(float(arr[0]), float(arr[1]), world_rect, draw_rect))
	return out


func _draw_closed_outline(poly: PackedVector2Array, color: Color, width: float) -> void:
	if poly.size() < 2:
		return
	var loop := poly.duplicate()
	loop.append(poly[0])
	draw_polyline(loop, color, width, true)


func _draw() -> void:
	var vp_size := get_viewport_rect().size
	if vp_size.x < 10.0 or vp_size.y < 10.0:
		vp_size = Vector2(1280.0, 720.0)

	# Deep charcoal obsidian Bay backdrop (GTA clarity + 1929 dark aesthetic)
	draw_rect(Rect2(Vector2.ZERO, vp_size), Color(0.055, 0.068, 0.088), true)
	if _world_map == null or not _world_map.is_loaded():
		return

	var map_area := Rect2(Vector2(24.0, 58.0), Vector2(vp_size.x - 360.0, vp_size.y - 84.0))
	draw_rect(map_area, Color(0.042, 0.052, 0.072), true)
	draw_rect(map_area, Color(0.22, 0.25, 0.30), false, 1.5)

	var world_rect := _get_viewport_world_bounds()

	# 1. Layer 1 Outer City Footprint (Bay/Hills frame)
	var outer_xz := _world_map.get_city_outer_footprint_xz()
	var outer_scr := _to_screen_poly(outer_xz, world_rect, map_area)
	if outer_scr.size() >= 3:
		draw_colored_polygon(outer_scr, Color(0.11, 0.125, 0.145))
		_draw_closed_outline(outer_scr, Color(0.36, 0.42, 0.50), 2.0)

	# 2. Layer 3 Game Neighborhoods (Expansion muted slate, Initial Playable luminous amber-tinted concrete)
	var reg := _world_map.get_registry()
	for nb: Dictionary in reg.get_all_neighborhoods():
		var gg: Dictionary = nb["game_geometry"] as Dictionary
		var scr := _to_screen_poly(gg.get("polygon_world_xz", []) as Array, world_rect, map_area)
		if scr.size() < 3:
			continue
		var is_init := bool(nb.get("in_initial_playable_region", false))
		var fill := Color(0.23, 0.21, 0.165) if is_init else Color(0.145, 0.155, 0.175)
		if String(nb["id"]) == "downtown_civic_core":
			fill = Color(0.29, 0.25, 0.16)
		elif String(nb["id"]) == "port_of_oakland" or String(nb["id"]) == "oakland_international_airport":
			fill = Color(0.16, 0.18, 0.20)
		draw_colored_polygon(scr, fill)
		var border := Color(0.90, 0.69, 0.22) if is_init else Color(0.32, 0.35, 0.40)
		_draw_closed_outline(scr, border, 2.0 if is_init else 1.1)

	# 3. Enclave Exclusion: City of Piedmont
	var pied := _world_map.get_piedmont_enclave()
	if not pied.is_empty():
		var p_scr := _to_screen_poly((pied["game_geometry"] as Dictionary)["polygon_world_xz"], world_rect, map_area)
		if p_scr.size() >= 3:
			draw_colored_polygon(p_scr, Color(0.08, 0.085, 0.10))
			_draw_closed_outline(p_scr, Color(0.70, 0.38, 0.36), 1.8)

	# 4. Hydrography: Lake Merritt Lagoon
	var lake := _world_map.get_lake_merritt_lagoon()
	if not lake.is_empty():
		var l_scr := _to_screen_poly((lake["game_geometry"] as Dictionary)["polygon_world_xz"], world_rect, map_area)
		if l_scr.size() >= 3:
			draw_colored_polygon(l_scr, Color(0.08, 0.18, 0.29))
			_draw_closed_outline(l_scr, Color(0.32, 0.62, 0.85), 2.0)

	# 5. Reference Corridors
	for corr: Variant in _world_map.get_reference_corridors():
		var cd: Dictionary = corr as Dictionary
		var pts := _to_screen_poly((cd["game_geometry"] as Dictionary)["polyline_world_xz"], world_rect, map_area)
		if pts.size() >= 2:
			var cls := String(cd.get("corridor_class", ""))
			var col := Color(0.86, 0.56, 0.26, 0.72) if cls == "freeway_corridor" else Color(0.86, 0.88, 0.90, 0.55)
			if cls == "hills_ridge_corridor":
				col = Color(0.45, 0.68, 0.48, 0.65)
			draw_polyline(pts, col, 2.2 if cls == "freeway_corridor" else 1.4, true)

	# 6. Existing Phase 3 120m x 120m Prototype Block (Block_0_0 at Origin)
	var block_poly_xz := [[-60.0, -60.0], [60.0, -60.0], [60.0, 60.0], [-60.0, 60.0]]
	var b_scr := _to_screen_poly(block_poly_xz, world_rect, map_area)
	draw_colored_polygon(b_scr, Color(0.95, 0.75, 0.24, 0.45))
	_draw_closed_outline(b_scr, Color(1.0, 0.88, 0.40), 2.4)

	if view_mode == "origin_block_0_0":
		# Draw 120m block grid overlay + Block_0_0 seam sockets for transition clarity
		for gx: int in range(-2, 3):
			var lx := float(gx) * 120.0 - 60.0
			draw_line(_world_to_screen(lx, -240.0, world_rect, map_area), _world_to_screen(lx, 240.0, world_rect, map_area), Color(0.50, 0.54, 0.62, 0.35), 1.0)
			draw_line(_world_to_screen(-240.0, lx, world_rect, map_area), _world_to_screen(240.0, lx, world_rect, map_area), Color(0.50, 0.54, 0.62, 0.35), 1.0)
		for sock_pos: Array in [[0.0, -60.0, "N (0,-60)"], [0.0, 60.0, "S (0,+60)"], [-60.0, 0.0, "W (-60,0)"], [60.0, 0.0, "E (+60,0)"]]:
			var sp := _world_to_screen(float(sock_pos[0]), float(sock_pos[1]), world_rect, map_area)
			draw_circle(sp, 5.0, Color(0.32, 0.88, 0.55))
			if _font != null:
				draw_string(_font, sp + Vector2(8.0, 4.0), String(sock_pos[2]), HORIZONTAL_ALIGNMENT_LEFT, 120.0, 10, Color(0.65, 0.98, 0.78))
		var op := _world_to_screen(0.0, 0.0, world_rect, map_area)
		draw_circle(op, 6.0, Color(1.0, 0.35, 0.30))

	# 7. Neighborhood & Enclave Labels (clip cleanly to map_area bounds, avoid label clutter)
	if _font != null:
		for nb: Dictionary in reg.get_all_neighborhoods():
			var nid := String(nb["id"])
			var is_init := bool(nb.get("in_initial_playable_region", false))
			if view_mode == "initial_playable" and not is_init:
				continue
			if view_mode == "full_city" and is_init and nid != "downtown_civic_core" and nid != "west_oakland_prescott" and nid != "lakeshore_grand_lake":
				continue
			if view_mode == "nw_coverage" and nid not in ["port_of_oakland", "west_oakland_prescott", "west_oakland_acorn_mcclymonds", "hoover_foster_pill_hill", "jack_london_waterfront"]:
				continue
			if view_mode == "temescal_boundary" and nid not in ["temescal_north_oakland", "hoover_foster_pill_hill", "west_oakland_acorn_mcclymonds", "rockridge_piedmont_ave"]:
				continue
			if view_mode == "origin_block_0_0" and nid != "downtown_civic_core":
				continue
			var c_xz: Array = (nb["game_geometry"] as Dictionary)["centroid_world_xz"]
			var pt := _world_to_screen(float(c_xz[0]), float(c_xz[1]), world_rect, map_area)
			if map_area.grow(-24.0).has_point(pt):
				var short_name := nid.replace("_", " ").to_upper()
				var lbl_off := Vector2(-54.0, -10.0 if is_init and view_mode == "initial_playable" else 4.0)
				if view_mode == "full_city":
					if nid == "downtown_civic_core":
						short_name = "DOWNTOWN"
						lbl_off = Vector2(-36.0, 26.0)
					elif nid == "west_oakland_prescott":
						short_name = "WEST OAKLAND"
						lbl_off = Vector2(-115.0, 22.0)
					elif nid == "lakeshore_grand_lake":
						short_name = "LAKE MERRITT"
						lbl_off = Vector2(-15.0, -18.0)
					elif nid == "hoover_foster_pill_hill":
						short_name = "HOOVER-FOSTER"
						lbl_off = Vector2(-95.0, -6.0)
					elif nid == "glenview_dimond_laurel":
						short_name = "GLENVIEW / DIMOND"
						lbl_off = Vector2(-8.0, 14.0)
					elif nid == "rockridge_piedmont_ave":
						short_name = "ROCKRIDGE"
						lbl_off = Vector2(-30.0, -4.0)
				elif view_mode == "initial_playable":
					if nid == "downtown_civic_core":
						lbl_off = Vector2(-58.0, -34.0)
					elif nid == "west_oakland_prescott":
						lbl_off = Vector2(-72.0, 20.0)
					elif nid == "old_oakland_chinatown":
						lbl_off = Vector2(-95.0, -12.0)
					elif nid == "cleveland_heights_eastlake":
						lbl_off = Vector2(-28.0, -10.0)
				elif view_mode == "origin_block_0_0":
					pt = _world_to_screen(-135.0, -82.0, world_rect, map_area)
					short_name = "DOWNTOWN CIVIC CORE (HOST DISTRICT)"
					lbl_off = Vector2(0.0, 0.0)
				draw_string(_font, pt + lbl_off, short_name, HORIZONTAL_ALIGNMENT_LEFT, 240.0, 10, Color(0.97, 0.94, 0.86) if is_init else Color(0.70, 0.74, 0.80))

		if view_mode == "nw_coverage":
			for vpt: Array in [[-354.462, -582.712, "EMERY_SOUTH_W"], [-369.874, -246.959, "MANDELA_W_GRAND"], [-678.101, -269.158, "PRESCOTT_NW"], [-684.706, -665.957, "EMERY_SW_BAY"]]:
				var vp_scr := _world_to_screen(float(vpt[0]), float(vpt[1]), world_rect, map_area)
				draw_circle(vp_scr, 4.5, Color(0.32, 0.92, 0.62))
				draw_string(_font, vp_scr + Vector2(8.0, 4.0), String(vpt[2]), HORIZONTAL_ALIGNMENT_LEFT, 160.0, 10, Color(0.72, 0.98, 0.80))
		elif view_mode == "temescal_boundary":
			for vpt: Array in [[-178.332, -1212.596, "EMERY_NORTH_BERK"], [-96.872, -610.460, "EMERY_SAN_PABLO"], [-354.462, -582.712, "EMERY_SOUTH_W"], [-101.269, -541.076, "I980_MACARTHUR"]]:
				var vp_scr := _world_to_screen(float(vpt[0]), float(vpt[1]), world_rect, map_area)
				draw_circle(vp_scr, 4.5, Color(0.32, 0.92, 0.62))
				draw_string(_font, vp_scr + Vector2(8.0, 4.0), String(vpt[2]), HORIZONTAL_ALIGNMENT_LEFT, 160.0, 10, Color(0.72, 0.98, 0.80))

		if not pied.is_empty():
			var pc: Array = (pied["game_geometry"] as Dictionary)["centroid_world_xz"]
			var ppt := _world_to_screen(float(pc[0]), float(pc[1]), world_rect, map_area)
			if map_area.grow(-20.0).has_point(ppt):
				draw_string(_font, ppt + Vector2(-44.0, 4.0), "PIEDMONT (EXCL)", HORIZONTAL_ALIGNMENT_LEFT, 120.0, 10, Color(0.88, 0.56, 0.52))

		var l_gnis := _world_map.get_lake_merritt_lagoon()
		if not l_gnis.is_empty():
			var lc: Array = (l_gnis["game_geometry"] as Dictionary)["centroid_world_xz"]
			var lpt := _world_to_screen(float(lc[0]), float(lc[1]), world_rect, map_area)
			if map_area.grow(-20.0).has_point(lpt) and view_mode == "initial_playable":
				draw_string(_font, lpt + Vector2(-38.0, -12.0), "LAKE MERRITT", HORIZONTAL_ALIGNMENT_LEFT, 120.0, 11, Color(0.68, 0.88, 1.0))

		# Draw official landmarks cleanly on zoomed & origin views (staggered vertically to minimize overlap)
		if view_mode == "initial_playable" or view_mode == "origin_block_0_0":
			var lms := _world_map.get_landmarks()
			for idx: int in range(lms.size()):
				var lm: Dictionary = lms[idx] as Dictionary
				var lm_id := String(lm["id"])
				if view_mode == "origin_block_0_0" and lm_id == "lm_lake_merritt_gnis":
					continue
				var wp: Array = (lm["game_geometry"] as Dictionary)["world_pos"]
				var lp := _world_to_screen(float(wp[0]), float(wp[2]), world_rect, map_area)
				if map_area.grow(-18.0).has_point(lp):
					draw_circle(lp, 3.8, Color(0.98, 0.82, 0.30))
					var x_off := 6.0
					var y_off := -4.0 if (idx % 2 == 0) else 12.0
					if lm_id == "lm_12th_bart":
						y_off = 14.0
					elif lm_id == "lm_fox_theater":
						y_off = 13.0
					elif lm_id == "lm_lake_merritt_bart":
						y_off = 13.0
					elif lm_id == "lm_city_hall":
						y_off = -10.0
					elif lm_id == "lm_omca":
						x_off = -150.0
						y_off = -10.0
					draw_string(_font, lp + Vector2(x_off, y_off), String(lm["name"]), HORIZONTAL_ALIGNMENT_LEFT, 190.0, 10, Color(0.98, 0.92, 0.72))

		# Mask right sidebar & bottom gutter cleanly so clipped geometry never bleeds behind legend
		draw_rect(Rect2(map_area.position.x + map_area.size.x + 1.0, 0.0, vp_size.x - (map_area.position.x + map_area.size.x), vp_size.y), Color(0.055, 0.068, 0.088), true)
		draw_rect(Rect2(0.0, 0.0, vp_size.x, map_area.position.y), Color(0.055, 0.068, 0.088), true)
		draw_rect(Rect2(0.0, map_area.position.y + map_area.size.y + 1.0, vp_size.x, vp_size.y - (map_area.position.y + map_area.size.y)), Color(0.055, 0.068, 0.088), true)
		draw_rect(map_area, Color(0.22, 0.25, 0.30), false, 1.5)

		# Compass rose & world metric scale bar inside map_area
		var c_pos := Vector2(map_area.position.x + map_area.size.x - 54.0, map_area.position.y + 42.0)
		draw_line(c_pos + Vector2(0, 14), c_pos + Vector2(0, -16), Color(0.95, 0.78, 0.30), 2.0)
		draw_line(c_pos + Vector2(-12, 0), c_pos + Vector2(14, 0), Color(0.75, 0.78, 0.82), 1.5)
		draw_string(_font, c_pos + Vector2(-14, -20), "N (-Z)", HORIZONTAL_ALIGNMENT_LEFT, 48.0, 10, Color(0.95, 0.78, 0.30))
		draw_string(_font, c_pos + Vector2(16, 4), "E", HORIZONTAL_ALIGNMENT_LEFT, 24.0, 10, Color(0.75, 0.78, 0.82))

		var bar_world_m := 1000.0 if view_mode == "full_city" else (120.0 if view_mode == "origin_block_0_0" else 250.0)
		var p_start := _world_to_screen(0.0, 0.0, world_rect, map_area)
		var p_end := _world_to_screen(bar_world_m, 0.0, world_rect, map_area)
		var bar_px := maxf(24.0, absf(p_end.x - p_start.x))
		var bar_orig := Vector2(map_area.position.x + 22.0, map_area.position.y + map_area.size.y - 24.0)
		draw_line(bar_orig, bar_orig + Vector2(bar_px, 0), Color(0.95, 0.78, 0.30), 3.0)
		var bar_label := "%d m world (%d km real @ 1:4)" % [int(bar_world_m), int(bar_world_m * 4.0 / 1000.0)] if bar_world_m >= 250.0 else "120 m = 1 Block (1:1 streets / 480 m real macro)"
		draw_string(_font, bar_orig + Vector2(0, -8.0), bar_label, HORIZONTAL_ALIGNMENT_LEFT, 340.0, 11, Color(0.95, 0.86, 0.60))

		# Header Bar & Legend Sidebar
		var mode_titles := {
			"full_city": "FULL OAKLAND GEOGRAPHIC FOUNDATION (MODERN ERA)",
			"initial_playable": "INITIAL PLAYABLE REGION (WEST OAKLAND - DOWNTOWN - LAKE MERRITT)",
			"nw_coverage": "NW COVERAGE FIX (PORT ARMY BASE / MANDELA / W GRAND)",
			"temescal_boundary": "TEMESCAL OUTER BORDER FIX (EMERYVILLE LINE ALIGNMENT)",
			"origin_block_0_0": "ORIGIN ANCHOR (CANDIDATE A) & 120M BLOCK_0_0 SEAMS"
		}
		var mode_title := String(mode_titles.get(view_mode, "OAKLAND GEOGRAPHIC PREVIEW"))
		draw_string(_font, Vector2(24.0, 32.0), "1929 GAME ST. — PHASE 4 M1: %s" % mode_title, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(0.95, 0.78, 0.30))

		var side_x := vp_size.x - 320.0
		var y := 66.0
		for line: String in [
			"GEOGRAPHIC SPEC SUMMARY",
			"Era: Modern-Day ('1929' Brand Only)",
			"Source CRS: EPSG:4326 / 4269 / 26943 / 2227",
			"Vertical Datum: USGS 3DEP NAVD88 (m)",
			"Anchor (LOCKED): Candidate A Civic Core",
			"   37.8045 N, -122.2714 W (13m) -> (0,0,0)",
			"Axes: +X=East  -Z=North  +Y=Up",
			"Macro Scale (LOCKED): 1:4 (0.25) XZ",
			"Block Lattice: 120m x 120m (1:1 streets)",
			"Mosaic Gaps / Residual: 0 gaps / 0.0 m2",
			"",
			"LAYER LEGEND",
			"[GOLD] Initial Playable (9 Districts)",
			"[GOLD BOX] Block_0_0 Prototype (120m)",
			"[SLATE] Expansion Districts (11)",
			"[BLUE] Lake Merritt Hydrography",
			"[RED] Piedmont Enclave (Excluded)",
			"[AMBER LINE] Freeway Corridors",
			"[WHITE LINE] Major Surface Arterials",
			"",
			"Keys: [1] City [2] Core [3] NW [4] Tem [5] 0_0"
		]:
			var col := Color(0.94, 0.78, 0.32) if (line.ends_with("SUMMARY") or line.ends_with("LEGEND")) else Color(0.84, 0.86, 0.89)
			draw_string(_font, Vector2(side_x, y), line, HORIZONTAL_ALIGNMENT_LEFT, 305.0, 11, col)
			y += 23.0
