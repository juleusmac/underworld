extends SceneTree

# Multi-run Godot 4.7.2 Compatibility Benchmark & 4-View Visual Proof Capture
# for THE UNDERWORLD Cinematic Graphic Novel POC (Golden Hour + Rainy Night).

func _initialize() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	var out_dir := "C:/Users/shatt/.gemini/antigravity/brain/492eac3d-837b-4afb-8da6-9bc9e4fcd091/"

	var t0 := Time.get_ticks_usec()
	var packed: PackedScene = load("res://scenes/world/oakland/west_oakland_graphic_novel_poc.tscn")
	var inst := packed.instantiate()
	var load_ms := float(Time.get_ticks_usec() - t0) / 1000.0
	inst.set("initial_mood", "golden_hour")
	root.add_child(inst)
	await process_frame
	await process_frame

	var cam: Camera3D = inst.get_node("Camera3D")

	# Camera A: Cinematic Third-Person Over-the-Shoulder behind Player looking down street toward Storefront, Victorian, Apartments, Coupe, Pedestrian & Skyline!
	var tps_pos := Vector3(-6.2, 2.25, 1.8)
	var tps_look := Vector3(-4.5, 3.1, -28.0)
	# Camera B: Wide Street-Level Corner Shot showing all 3 Distinct Buildings, Storefront, Traffic Signal, OAKLAND Banner, Coupe, Mural & Horizon Skyline!
	var st_pos := Vector3(5.8, 3.2, 6.5)
	var st_look := Vector3(-6.5, 4.4, -22.0)

	# 1. Golden Hour — Third-Person Hero Shot + Multi-Run Benchmark
	cam.fov = 50.0
	cam.look_at_from_position(tps_pos, tps_look, Vector3.UP)
	await _warmup_and_save(out_dir + "gn_poc_golden_hour_tps.png", 35)
	await _run_bench("gn_poc_golden_hour", load_ms, 180, 2)

	# 2. Golden Hour — Wide Street-Level Shot
	cam.fov = 52.0
	cam.look_at_from_position(st_pos, st_look, Vector3.UP)
	await _warmup_and_save(out_dir + "gn_poc_golden_hour_street.png", 16)

	# 3. Rainy Night — Third-Person Hero Shot + Multi-Run Benchmark
	inst.call("set_mood", "rainy_night")
	cam.fov = 50.0
	cam.look_at_from_position(tps_pos, tps_look, Vector3.UP)
	await _warmup_and_save(out_dir + "gn_poc_rainy_night_tps.png", 35)
	await _run_bench("gn_poc_rainy_night", load_ms, 180, 2)

	# 4. Rainy Night — Wide Street-Level Shot
	cam.fov = 52.0
	cam.look_at_from_position(st_pos, st_look, Vector3.UP)
	await _warmup_and_save(out_dir + "gn_poc_rainy_night_street.png", 16)

	quit(0)

func _warmup_and_save(path: String, frames: int) -> void:
	for _i in range(frames):
		await process_frame
	var img := root.get_texture().get_image()
	if img != null:
		img.save_png(path)
		print("SAVED_GN_PNG: " + path)

func _run_bench(label: String, load_ms: float, frames_per_run: int, runs: int) -> void:
	var all_times: Array[float] = []
	var sum_draws := 0.0; var sum_prims := 0.0; var sum_cpu := 0.0
	var vp := root.get_viewport_rid()
	var total_f := frames_per_run * runs
	for _r in range(runs):
		var prev := Time.get_ticks_usec()
		for _f in range(frames_per_run):
			await process_frame
			var now := Time.get_ticks_usec()
			all_times.append(float(now - prev) / 1000.0)
			prev = now
			sum_draws += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
			sum_prims += Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
			sum_cpu += RenderingServer.viewport_get_measured_render_time_cpu(vp)
	all_times.sort()
	var tot := 0.0
	for t in all_times: tot += t
	var avg_ms := tot / float(all_times.size())
	var p50 := all_times[int(all_times.size() * 0.50)]
	var p95 := all_times[mini(all_times.size() - 1, int(all_times.size() * 0.95))]
	var wn := maxi(3, int(ceil(float(all_times.size()) * 0.01)))
	var wsum := 0.0
	for wi in range(all_times.size() - wn, all_times.size()): wsum += all_times[wi]
	var low1_ms := wsum / float(wn)
	var vram := Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0
	var tex_mb := Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1048576.0
	print("GN_BENCH label=%s frames=%d load_ms=%.1f avg_fps=%.1f true_low1_fps=%.1f p50_ms=%.2f p95_ms=%.2f cpu_ms=%.2f draws=%.0f prims=%.0f vram_mb=%.2f tex_mb=%.2f" % [
		label, total_f, load_ms, 1000.0 / maxf(0.001, avg_ms), 1000.0 / maxf(0.001, low1_ms),
		p50, p95, sum_cpu / float(total_f), sum_draws / float(total_f), sum_prims / float(total_f), vram, tex_mb
	])
