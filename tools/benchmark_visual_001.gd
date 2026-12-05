extends SceneTree

# Repeatable Godot 4.7.2 Compatibility Performance Benchmark Harness (VISUAL-001B/C)
# Usage:
#   godot --path <proj> --rendering-driver opengl3 --rendering-method gl_compatibility \
#         --resolution 1280x720 --script tools/benchmark_visual_001.gd -- \
#         --scene res://... --mode day|night --pop 0|10|30|60 --frames 120 \
#         --cam x,y,z,lx,ly,lz --out <png_path> --label <name>

func _initialize() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var args := OS.get_cmdline_user_args()
	var scene_path := "res://scenes/world/oakland/oakland_block.tscn"
	var mode := "day"
	var pop_count := 0
	var sample_frames := 90
	var warmup_frames := 20
	var out_png := ""
	var label := "benchmark"
	var cam_pos := Vector3(0.0, 2.2, 34.0)
	var cam_look := Vector3(0.0, 4.5, 0.0)
	var use_custom_cam := false

	for i in range(args.size()):
		if args[i] == "--scene" and i + 1 < args.size():
			scene_path = args[i + 1]
		elif args[i] == "--mode" and i + 1 < args.size():
			mode = args[i + 1]
		elif args[i] == "--pop" and i + 1 < args.size():
			pop_count = int(args[i + 1])
		elif args[i] == "--frames" and i + 1 < args.size():
			sample_frames = int(args[i + 1])
		elif args[i] == "--out" and i + 1 < args.size():
			out_png = args[i + 1]
		elif args[i] == "--label" and i + 1 < args.size():
			label = args[i + 1]
		elif args[i] == "--cam" and i + 1 < args.size():
			var p := args[i + 1].split(",")
			if p.size() == 6:
				cam_pos = Vector3(p[0].to_float(), p[1].to_float(), p[2].to_float())
				cam_look = Vector3(p[3].to_float(), p[4].to_float(), p[5].to_float())
				use_custom_cam = true

	var t0 := Time.get_ticks_usec()
	var packed: PackedScene = load(scene_path)
	if packed == null:
		printerr("BENCH_FAIL: Cannot load " + scene_path)
		quit(2)
		return
	var inst := packed.instantiate()
	root.add_child(inst)
	var load_ms := float(Time.get_ticks_usec() - t0) / 1000.0

	# Configure Day/Night & Population if supported by scene
	if inst.has_method("set_time_of_day"):
		inst.call("set_time_of_day", mode)
	if inst.has_method("set_population_stress"):
		inst.call("set_population_stress", pop_count)

	# Ensure active Camera3D & Environment for standalone block scenes (e.g. oakland_block.tscn)
	var existing_cam := _find_camera(inst)
	if existing_cam == null or use_custom_cam:
		if existing_cam != null:
			existing_cam.current = false
		var cam := Camera3D.new()
		cam.fov = 52.0
		cam.near = 0.1
		cam.far = 350.0
		cam.current = true
		root.add_child(cam)
		cam.look_at_from_position(cam_pos, cam_look, Vector3.UP)

	if _find_env(inst) == null:
		var env_node := WorldEnvironment.new()
		var env := Environment.new()
		var sky := Sky.new()
		var sm := ProceduralSkyMaterial.new()
		sm.sky_top_color = Color(0.22, 0.44, 0.74) if mode == "day" else Color(0.04, 0.07, 0.14)
		sm.sky_horizon_color = Color(0.72, 0.78, 0.86) if mode == "day" else Color(0.09, 0.13, 0.22)
		sky.sky_material = sm
		env.background_mode = Environment.BG_SKY
		env.sky = sky
		env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
		env.ambient_light_sky_contribution = 0.55 if mode == "day" else 0.35
		env.tonemap_mode = Environment.TONE_MAPPER_ACES
		env_node.environment = env
		root.add_child(env_node)

		var sun := DirectionalLight3D.new()
		sun.light_energy = 1.25 if mode == "day" else 0.25
		sun.shadow_enabled = true
		sun.look_at_from_position(Vector3(35, 45, 30), Vector3.ZERO, Vector3.UP)
		root.add_child(sun)

	# Warmup frames
	for _w in range(warmup_frames):
		await process_frame

	# Inventory static & runtime-built scene stats after _ready() and warmup
	var stats := _collect_scene_inventory(inst)

	# Capture proof screenshot if requested
	if out_png != "":
		var img := root.get_texture().get_image()
		if img != null:
			img.save_png(out_png)
			print("SAVED_PNG: " + out_png)

	# Measure uncapped frame times & render counters
	var frame_ms_list: Array[float] = []
	var sum_draws := 0.0
	var sum_objs := 0.0
	var sum_prims := 0.0
	var prev_us := Time.get_ticks_usec()

	for _f in range(sample_frames):
		await process_frame
		var now_us := Time.get_ticks_usec()
		frame_ms_list.append(float(now_us - prev_us) / 1000.0)
		prev_us = now_us
		sum_draws += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		sum_objs += Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)
		sum_prims += Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)

	frame_ms_list.sort()
	var total_ms := 0.0
	for v in frame_ms_list:
		total_ms += v
	var avg_ms := total_ms / float(frame_ms_list.size())
	var p50_ms := frame_ms_list[int(frame_ms_list.size() * 0.50)]
	var p99_ms := frame_ms_list[mini(frame_ms_list.size() - 1, int(frame_ms_list.size() * 0.99))]
	var max_ms := frame_ms_list[frame_ms_list.size() - 1]
	var avg_fps := 1000.0 / maxf(0.001, avg_ms)
	var low1_fps := 1000.0 / maxf(0.001, p99_ms)

	var vram_mb := Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0
	var tex_mb := Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1048576.0
	var buf_mb := Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED) / 1048576.0
	var static_mb := Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0

	print("BENCH_RESULT label=%s mode=%s pop=%d load_ms=%.2f avg_fps=%.1f low1_fps=%.1f avg_ms=%.2f p50_ms=%.2f p99_ms=%.2f max_ms=%.2f draws=%.0f objs=%.0f prims=%.0f vram_mb=%.2f tex_mb=%.2f buf_mb=%.2f ram_mb=%.2f meshes=%d multimeshes=%d mats=%d texs=%d lights=%d" % [
		label, mode, pop_count, load_ms, avg_fps, low1_fps, avg_ms, p50_ms, p99_ms, max_ms,
		sum_draws / float(sample_frames), sum_objs / float(sample_frames), sum_prims / float(sample_frames),
		vram_mb, tex_mb, buf_mb, static_mb,
		stats["meshes"], stats["multimeshes"], stats["mats"], stats["texs"], stats["lights"]
	])
	quit(0)

func _find_camera(n: Node) -> Camera3D:
	if n is Camera3D:
		return n as Camera3D
	for c in n.get_children():
		var r := _find_camera(c)
		if r != null:
			return r
	return null

func _find_env(n: Node) -> WorldEnvironment:
	if n is WorldEnvironment:
		return n as WorldEnvironment
	for c in n.get_children():
		var r := _find_env(c)
		if r != null:
			return r
	return null

func _collect_scene_inventory(root_node: Node) -> Dictionary:
	var meshes := 0
	var multimeshes := 0
	var lights := 0
	var mat_ids := {}
	var tex_ids := {}
	var stack: Array[Node] = [root_node]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D:
			meshes += 1
			var mi := n as MeshInstance3D
			_track_mat(mi.material_override, mat_ids, tex_ids)
			if mi.mesh != null:
				for si in range(mi.mesh.get_surface_count()):
					_track_mat(mi.mesh.surface_get_material(si), mat_ids, tex_ids)
		elif n is MultiMeshInstance3D:
			multimeshes += 1
			var mmi := n as MultiMeshInstance3D
			_track_mat(mmi.material_override, mat_ids, tex_ids)
			if mmi.multimesh != null and mmi.multimesh.mesh != null:
				for si in range(mmi.multimesh.mesh.get_surface_count()):
					_track_mat(mmi.multimesh.mesh.surface_get_material(si), mat_ids, tex_ids)
		elif n is Light3D:
			lights += 1
		for c in n.get_children():
			stack.append(c)
	return {"meshes": meshes, "multimeshes": multimeshes, "mats": mat_ids.size(), "texs": tex_ids.size(), "lights": lights}

func _track_mat(m: Material, mat_ids: Dictionary, tex_ids: Dictionary) -> void:
	if m == null:
		return
	mat_ids[m.get_instance_id()] = true
	if m is StandardMaterial3D:
		var sm := m as StandardMaterial3D
		for t in [sm.albedo_texture, sm.normal_texture, sm.roughness_texture, sm.emission_texture]:
			if t != null:
				tex_ids[t.get_instance_id()] = true
