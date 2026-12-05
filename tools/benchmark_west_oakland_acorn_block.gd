extends SceneTree

# Repeatable Godot 4.7.2 Compatibility Benchmark & Visual Proof Capture for
# West Oakland Representative Production Block (Acorn + Adeline St Corridor).

func _initialize() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var out_dir := "C:/Users/shatt/.gemini/antigravity/brain/492eac3d-837b-4afb-8da6-9bc9e4fcd091/"

	var t0 := Time.get_ticks_usec()
	var packed: PackedScene = load("res://scenes/world/oakland/west_oakland_acorn_production_block.tscn")
	if packed == null:
		printerr("FAIL_LOAD production block")
		quit(2)
		return
	var inst := packed.instantiate()
	root.add_child(inst)
	var load_ms := float(Time.get_ticks_usec() - t0) / 1000.0

	for _w in range(30):
		await process_frame

	var cam := inst.get_node("Camera3D") as Camera3D
	cam.current = true
	var ty := func(x: float, z: float) -> float:
		return float(inst.call("sample_terrain_y", x, z))

	print("ACORN_FOOTPRINTS_VERIFIED=" + str(inst.get("acorn_footprint_count")))
	print("LOAD_PROFILE=" + JSON.stringify(inst.get("load_profile")))
	var inv := _inventory(inst)

	# 1. Daytime Street-Level (Adeline & 8th looking toward Acorn Corner Storefront, Trees & Parked Sedans)
	inst.call("set_time_of_day", "day")
	cam.fov = 52.0
	var street_pos := Vector3(-1432.0, ty.call(-1432.0, -24.0) + 2.6, -24.0)
	var street_look := Vector3(-1360.0, ty.call(-1360.0, -76.0) + 4.2, -76.0)
	cam.look_at_from_position(street_pos, street_look, Vector3.UP)
	await _warmup_and_save(out_dir + "prod_acorn_day_street.png", 30)
	await _run_bench("acorn_prod_day_street", load_ms, 120, inv)

	# 2. Nighttime Wet-Road Street-Level (Exact same camera for Day/Night comparison!)
	inst.call("set_time_of_day", "night")
	cam.look_at_from_position(street_pos, street_look, Vector3.UP)
	await _warmup_and_save(out_dir + "prod_acorn_night_street.png", 30)
	await _run_bench("acorn_prod_night_street", load_ms, 120, inv)

	# 3. Third-Person Player Perspective (Golden Hour over-the-shoulder behind player on Adeline St!)
	inst.call("set_time_of_day", "day")
	cam.fov = 52.0
	var tps_pos := Vector3(-1418.0, ty.call(-1418.0, -29.0) + 1.95, -29.0)
	var tps_look := Vector3(-1406.0, ty.call(-1406.0, -68.0) + 2.4, -68.0)
	cam.look_at_from_position(tps_pos, tps_look, Vector3.UP)
	await _warmup_and_save(out_dir + "prod_acorn_tps_player.png", 12)

	# 4. Acorn Central Courtyard (Daytime street-level inside real Acorn plaza)
	cam.fov = 54.0
	var ct_pos := Vector3(-1305.0, ty.call(-1305.0, -92.0) + 2.4, -92.0)
	var ct_look := Vector3(-1215.0, ty.call(-1215.0, -118.0) + 4.2, -118.0)
	cam.look_at_from_position(ct_pos, ct_look, Vector3.UP)
	await _warmup_and_save(out_dir + "prod_acorn_courtyard_day.png", 6)

	# 5. Elevated Overview (Daytime proving exact OSM footprints & Adeline/Filbert/8th/10th grid)
	cam.fov = 46.0
	cam.look_at_from_position(Vector3(-1455.0, 145.0, 75.0), Vector3(-1276.0, -4.0, -97.0), Vector3.UP)
	await _warmup_and_save(out_dir + "prod_acorn_overview_day.png", 6)

	# Also benchmark pre-baked binary scene (.scn) load time if baked scene exists
	var baked_path := "res://scenes/world/oakland/west_oakland_acorn_production_baked.scn"
	if ResourceLoader.exists(baked_path):
		var tb0 := Time.get_ticks_usec()
		var bp: PackedScene = load(baked_path)
		var bi := bp.instantiate()
		var baked_load_ms := float(Time.get_ticks_usec() - tb0) / 1000.0
		print("PREBAKED_LOAD_MS=%.2f" % baked_load_ms)
		bi.free()

	quit(0)

func _warmup_and_save(path: String, frames: int) -> void:
	for _i in range(frames):
		await process_frame
	var img := root.get_texture().get_image()
	if img != null:
		img.save_png(path)
		print("SAVED_PROD_PNG: " + path)

func _run_bench(label: String, load_ms: float, sample_frames: int, inv: Dictionary) -> void:
	var times: Array[float] = []
	var sum_draws := 0.0; var sum_objs := 0.0; var sum_prims := 0.0
	var prev := Time.get_ticks_usec()
	for _f in range(sample_frames):
		await process_frame
		var now := Time.get_ticks_usec()
		times.append(float(now - prev) / 1000.0)
		prev = now
		sum_draws += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		sum_objs += Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)
		sum_prims += Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)

	times.sort()
	var total := 0.0
	for t in times:
		total += t
	var avg_ms := total / float(times.size())
	var p50_ms := times[int(times.size() * 0.50)]
	var p95_ms := times[mini(times.size() - 1, int(times.size() * 0.95))]
	var p99_ms := times[mini(times.size() - 1, int(times.size() * 0.99))]
	var vram_mb := Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0
	var ram_mb := Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0
	print("PROD_BENCH label=%s load_ms=%.1f avg_fps=%.1f low1_fps=%.1f avg_ms=%.2f p50_ms=%.2f p95_ms=%.2f p99_ms=%.2f draws=%.0f objs=%.0f prims=%.0f vram_mb=%.2f ram_mb=%.2f meshes=%d multimeshes=%d mats=%d texs=%d lights=%d" % [
		label, load_ms, 1000.0 / maxf(0.001, avg_ms), 1000.0 / maxf(0.001, p99_ms),
		avg_ms, p50_ms, p95_ms, p99_ms,
		sum_draws / float(sample_frames), sum_objs / float(sample_frames), sum_prims / float(sample_frames),
		vram_mb, ram_mb, inv["meshes"], inv["mm"], inv["mats"], inv["texs"], inv["lights"]
	])

func _inventory(r: Node) -> Dictionary:
	var meshes := 0; var mm := 0; var lights := 0
	var mats := {}; var texs := {}
	var stack: Array[Node] = [r]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D:
			meshes += 1
			_tm((n as MeshInstance3D).material_override, mats, texs)
		elif n is MultiMeshInstance3D:
			mm += 1
			_tm((n as MultiMeshInstance3D).material_override, mats, texs)
		elif n is Light3D:
			lights += 1
		for c in n.get_children():
			stack.append(c)
	return {"meshes": meshes, "mm": mm, "mats": mats.size(), "texs": texs.size(), "lights": lights}

func _tm(m: Material, mats: Dictionary, texs: Dictionary) -> void:
	if m == null:
		return
	mats[m.get_instance_id()] = true
	if m is StandardMaterial3D:
		var sm := m as StandardMaterial3D
		for t in [sm.albedo_texture, sm.normal_texture]:
			if t != null:
				texs[t.get_instance_id()] = true
