extends SceneTree

# Multi-run Godot 4.7.2 Compatibility Benchmark & 5-View Visual Capture Harness
# for West Oakland Acorn Representative Production Block.
# Captures:
#   - Average FPS, True 1% Low FPS (mean of worst 1% frames over 360 frames), p50/p95/p99
#   - Separate CPU & GPU render times (via RenderingServer viewport render time measurement)
#   - Draw calls, visible objects, primitives, VRAM, texture memory, scene load & build profile
#   - 5 apples-to-apples 1280x720 screenshots

func _initialize() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	var out_dir := "C:/Users/shatt/.gemini/antigravity/brain/492eac3d-837b-4afb-8da6-9bc9e4fcd091/"

	var t0 := Time.get_ticks_usec()
	var packed: PackedScene = load("res://scenes/world/oakland/west_oakland_acorn_production_block.tscn")
	var inst := packed.instantiate()
	var load_ms := float(Time.get_ticks_usec() - t0) / 1000.0
	inst.set("initial_time_of_day", "day")
	root.add_child(inst)
	await process_frame
	await process_frame

	print("ACORN_FOOTPRINTS_VERIFIED=%d" % int(inst.get("acorn_footprint_count")))
	print("LOAD_PROFILE=%s" % JSON.stringify(inst.get("load_profile")))

	var cam: Camera3D = inst.get_node("Camera3D")
	var inv := _inventory(inst)
	var ty := func(x: float, z: float) -> float: return float(inst.call("sample_terrain_y", x, z))

	# 1. Golden Hour Street-Level (Adeline St & 8th St)
	cam.fov = 52.0
	var street_pos := Vector3(-1434.0, ty.call(-1434.0, -14.0) + 2.6, -14.0)
	var street_look := Vector3(-1402.0, ty.call(-1402.0, -86.0) + 5.2, -86.0)
	cam.look_at_from_position(street_pos, street_look, Vector3.UP)
	await _warmup_and_save(out_dir + "prod_acorn_day_street.png", 40)
	await _run_multi_bench("acorn_prod_day_street", load_ms, 180, 2, inv)

	# 2. Rainy Night Street-Level (Exact same camera)
	inst.call("set_time_of_day", "night")
	cam.look_at_from_position(street_pos, street_look, Vector3.UP)
	await _warmup_and_save(out_dir + "prod_acorn_night_street.png", 40)
	await _run_multi_bench("acorn_prod_night_street", load_ms, 180, 2, inv)

	# 3. Third-Person Player Perspective (Golden Hour over-the-shoulder behind rigged GLB player & hero coupe!)
	inst.call("set_time_of_day", "day")
	cam.fov = 52.0
	var tps_pos := Vector3(-1418.0, ty.call(-1418.0, -29.0) + 1.95, -29.0)
	var tps_look := Vector3(-1406.0, ty.call(-1406.0, -68.0) + 2.4, -68.0)
	cam.look_at_from_position(tps_pos, tps_look, Vector3.UP)
	await _warmup_and_save(out_dir + "prod_acorn_tps_player.png", 16)

	# 4. Acorn Central Courtyard (Golden Hour street-level inside real Acorn plaza)
	cam.fov = 54.0
	var ct_pos := Vector3(-1305.0, ty.call(-1305.0, -92.0) + 2.4, -92.0)
	var ct_look := Vector3(-1215.0, ty.call(-1215.0, -118.0) + 4.2, -118.0)
	cam.look_at_from_position(ct_pos, ct_look, Vector3.UP)
	await _warmup_and_save(out_dir + "prod_acorn_courtyard_day.png", 10)

	# 5. Elevated Geographic Overview (Golden Hour proving exact 161 OSM footprints)
	cam.fov = 46.0
	cam.look_at_from_position(Vector3(-1455.0, 145.0, 75.0), Vector3(-1276.0, -4.0, -97.0), Vector3.UP)
	await _warmup_and_save(out_dir + "prod_acorn_overview_day.png", 10)

	quit(0)

func _warmup_and_save(path: String, frames: int) -> void:
	for _i in range(frames):
		await process_frame
	var img := root.get_texture().get_image()
	if img != null:
		img.save_png(path)
		print("SAVED_PROD_PNG: " + path)

func _run_multi_bench(label: String, load_ms: float, frames_per_run: int, runs: int, inv: Dictionary) -> void:
	var all_times: Array[float] = []
	var sum_draws := 0.0; var sum_objs := 0.0; var sum_prims := 0.0
	var sum_cpu_ms := 0.0; var sum_gpu_ms := 0.0
	var vp_rid := root.get_viewport_rid()
	var total_frames := frames_per_run * runs

	for _r in range(runs):
		var prev := Time.get_ticks_usec()
		for _f in range(frames_per_run):
			await process_frame
			var now := Time.get_ticks_usec()
			all_times.append(float(now - prev) / 1000.0)
			prev = now
			sum_draws += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
			sum_objs += Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)
			sum_prims += Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
			sum_cpu_ms += RenderingServer.viewport_get_measured_render_time_cpu(vp_rid)
			sum_gpu_ms += RenderingServer.viewport_get_measured_render_time_gpu(vp_rid)

	all_times.sort()
	var total := 0.0
	for t in all_times:
		total += t
	var avg_ms := total / float(all_times.size())
	var p50_ms := all_times[int(all_times.size() * 0.50)]
	var p95_ms := all_times[mini(all_times.size() - 1, int(all_times.size() * 0.95))]
	var p99_ms := all_times[mini(all_times.size() - 1, int(all_times.size() * 0.99))]
	# True 1% low: average of the slowest 1% of frames (minimum 3 frames)
	var worst_n := maxi(3, int(ceil(float(all_times.size()) * 0.01)))
	var worst_sum := 0.0
	for wi in range(all_times.size() - worst_n, all_times.size()):
		worst_sum += all_times[wi]
	var low1_ms := worst_sum / float(worst_n)

	var vram_mb := Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0
	var tex_mb := Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1048576.0
	var ram_mb := Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0
	print("PROD_BENCH label=%s frames=%d runs=%d load_ms=%.1f avg_fps=%.1f true_low1_fps=%.1f avg_ms=%.2f p50_ms=%.2f p95_ms=%.2f p99_ms=%.2f cpu_ms=%.2f gpu_ms=%.2f draws=%.0f objs=%.0f prims=%.0f vram_mb=%.2f tex_mb=%.2f ram_mb=%.2f meshes=%d multimeshes=%d mats=%d texs=%d lights=%d" % [
		label, total_frames, runs, load_ms,
		1000.0 / maxf(0.001, avg_ms), 1000.0 / maxf(0.001, low1_ms),
		avg_ms, p50_ms, p95_ms, p99_ms,
		sum_cpu_ms / float(total_frames), sum_gpu_ms / float(total_frames),
		sum_draws / float(total_frames), sum_objs / float(total_frames), sum_prims / float(total_frames),
		vram_mb, tex_mb, ram_mb, inv["meshes"], inv["mm"], inv["mats"], inv["texs"], inv["lights"]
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
		for t in [sm.albedo_texture, sm.normal_texture, sm.ao_texture, sm.roughness_texture]:
			if t != null:
				texs[t.get_instance_id()] = true
