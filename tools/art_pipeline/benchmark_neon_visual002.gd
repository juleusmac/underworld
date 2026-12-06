extends SceneTree
## Standardized Performance & Visual Benchmark Harness for NEON-VISUAL-002
## Records: avg FPS, 1% low FPS, avg frame time (ms), draw calls, triangle/primitive count,
## VRAM (MB), scene load time (ms), Jolt Physics & 161 Acorn footprints verification.
## Usage:
##   godot --path <proj> --rendering-method gl_compatibility --script res://tools/art_pipeline/benchmark_neon_visual002.gd -- --tag before --out <json_path>

const OUT_DIR := "C:/Users/shatt/.gemini/antigravity/brain/492eac3d-837b-4afb-8da6-9bc9e4fcd091"

func _init() -> void:
	call_deferred("_run")

func _parse_arg(flag: String, default_val: String) -> String:
	var args := OS.get_cmdline_user_args()
	for i in range(args.size()):
		if args[i] == flag and i + 1 < args.size():
			return args[i + 1]
	return default_val

func _run() -> void:
	# Disable VSync during benchmark so we measure true unlocked GPU/CPU FPS (not 30 Hz half-refresh quantization)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var tag := _parse_arg("--tag", "before")
	var capture_shots := _parse_arg("--shots", "0") == "1"
	var capture_anim := _parse_arg("--anim", "0") == "1"
	var json_out := _parse_arg("--out", OUT_DIR + "/scratch/bench_" + tag + ".json")

	var t_load0 := Time.get_ticks_usec()
	var scene_res: PackedScene = load("res://scenes/world/oakland/west_oakland_underworld_dir_d_poc.tscn")
	var world := scene_res.instantiate() as WestOaklandUnderworldDirDPOC
	root.add_child(world)
	await process_frame
	await process_frame
	var load_ms := float(Time.get_ticks_usec() - t_load0) / 1000.0

	for _i in range(12):
		await physics_frame

	var cam := Camera3D.new()
	cam.fov = 58.0
	cam.near = 0.1
	cam.far = 2200.0
	world.add_child(cam)
	cam.make_current()

	var py := world.sample_terrain_y(-1425.2, -31.5)
	var tps_pos := Vector3(-1426.0, py + 1.82, -27.4)
	var tps_look := Vector3(-1422.5, py + 1.45, -46.0)
	cam.global_position = tps_pos
	cam.look_at(tps_look, Vector3.UP)

	var modes := ["daytime", "golden_hour", "rainy_night"]
	var perf := {}

	for mode in modes:
		world.set_lighting_mode(mode)
		# Warm up pipeline & shaders cleanly
		for _w in range(15):
			await process_frame

		var frame_times_ms: Array[float] = []
		var n_frames := 60
		var t_prev := Time.get_ticks_usec()
		for _f in range(n_frames):
			await process_frame
			var t_now := Time.get_ticks_usec()
			frame_times_ms.append(float(t_now - t_prev) / 1000.0)
			t_prev = t_now

		var sum_ms := 0.0
		for ft in frame_times_ms:
			sum_ms += ft
		var avg_ms := sum_ms / float(n_frames)
		var avg_fps := 1000.0 / maxf(avg_ms, 0.001)

		var sorted_ms := frame_times_ms.duplicate()
		sorted_ms.sort()
		# 1% low FPS corresponds to 99th percentile (slowest) frame time
		var p99_idx := mini(sorted_ms.size() - 1, int(ceil(float(sorted_ms.size()) * 0.99)) - 1)
		var p99_ms: float = float(sorted_ms[p99_idx])
		var low1_fps := 1000.0 / maxf(p99_ms, 0.001)

		perf[mode] = {
			"avg_fps": snapped(avg_fps, 0.1),
			"low_1pct_fps": snapped(low1_fps, 0.1),
			"avg_frame_ms": snapped(avg_ms, 0.2),
			"p99_frame_ms": snapped(p99_ms, 0.2),
			"draw_calls": int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
			"primitives_tris": int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)),
			"vram_mb": snapped(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / (1024.0 * 1024.0), 0.1),
		}

	var captured_files: Array[String] = []
	if capture_shots:
		var cameras := {
			"full_block": [Vector3(-1442.0, py + 18.0, 2.0), Vector3(-1395.0, py + 2.0, -78.0)],
			"street_bldg": [Vector3(-1426.5, py + 3.6, -30.5), Vector3(-1418.0, py + 5.2, -52.0)],
			"storefront": [Vector3(-1423.2, py + 2.0, -39.5), Vector3(-1418.0, py + 2.4, -52.0)],
			"tps": [tps_pos, tps_look],
			"player_stand": [Vector3(-1423.5, py + 1.42, -33.2), Vector3(-1425.2, py + 1.18, -31.5)],
			"pedestrian": [Vector3(-1425.6, py + 1.38, -38.8), Vector3(-1427.6, py + 1.15, -40.8)],
		}
		var shot_plan := [
			["golden_hour", "full_block", "nv002_full_block_golden_hour.png"],
			["golden_hour", "street_bldg", "nv002_street_buildings_golden_hour.png"],
			["golden_hour", "storefront", "nv002_storefront_sidewalk_golden_hour.png"],
			["daytime", "tps", "nv002_daytime_tps.png"],
			["golden_hour", "tps", "nv002_golden_hour_tps.png"],
			["rainy_night", "tps", "nv002_rainy_night_tps.png"],
			["daytime", "player_stand", "nv002_player_standing.png"],
			["daytime", "pedestrian", "nv002_pedestrian_idle.png"],
		]
		var cur_m := ""
		for s in shot_plan:
			var m: String = s[0]
			var ck: String = s[1]
			var fn: String = s[2]
			if m != cur_m:
				world.set_lighting_mode(m)
				cur_m = m
				for _w in range(6):
					await process_frame
			var cs: Array = cameras[ck]
			cam.global_position = cs[0]
			cam.look_at(cs[1], Vector3.UP)
			await process_frame
			await process_frame
			root.get_texture().get_image().save_png(OUT_DIR + "/" + fn)
			captured_files.append(fn)

		# Capture playable character moving (Walk animation + forward displacement!)
		world.set_lighting_mode("daytime")
		if world.has_method("set_character_demo_motion"):
			world.call("set_character_demo_motion", true)
		for _w in range(18):
			await process_frame
		var p_pos := world.player_node.global_position if world.player_node != null else Vector3(-1425.2, py, -31.5)
		cam.global_position = p_pos + Vector3(2.2, 1.45, -2.4)
		cam.look_at(p_pos + Vector3(0.0, 1.15, 0.0), Vector3.UP)
		await process_frame
		await process_frame
		root.get_texture().get_image().save_png(OUT_DIR + "/nv002_player_moving.png")
		captured_files.append("nv002_player_moving.png")

	# Capture animated sequence frames for MP4/GIF video evidence (24 frames of live walking + lighting)
	if capture_anim:
		var anim_dir := OUT_DIR + "/scratch/nv002_video_frames"
		DirAccess.make_dir_recursive_absolute(anim_dir)
		world.set_lighting_mode("golden_hour")
		if world.has_method("set_character_demo_motion"):
			world.call("set_character_demo_motion", true)
		cam.global_position = tps_pos
		cam.look_at(tps_look, Vector3.UP)
		for fi in range(36):
			if fi == 12:
				world.set_lighting_mode("daytime")
			elif fi == 24:
				world.set_lighting_mode("rainy_night")
			for _st in range(3):
				await process_frame
			root.get_texture().get_image().save_png(anim_dir + "/frame_%03d.png" % fi)

	var report := {
		"tag": tag,
		"godot_version": Engine.get_version_info().string,
		"renderer": str(ProjectSettings.get_setting("rendering/renderer/rendering_method", "")),
		"physics_engine": str(ProjectSettings.get_setting("physics/3d/physics_engine", "")),
		"resolution": [root.size.x, root.size.y],
		"camera_tps_pos": [snapped(tps_pos.x, 0.01), snapped(tps_pos.y, 0.01), snapped(tps_pos.z, 0.01)],
		"acorn_footprints_verified": world.acorn_footprint_count,
		"load_time_ms": snapped(load_ms, 0.1),
		"performance": perf,
		"captured_files": captured_files,
	}
	var f := FileAccess.open(json_out, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(report, "\t"))
		f.close()
	print("BENCH_OK:", JSON.stringify(report))
	quit(0)
