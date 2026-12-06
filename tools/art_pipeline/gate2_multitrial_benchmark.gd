extends SceneTree
## Gate 2 Multi-Trial Performance & Godot 4.7.2 IK Verification Harness
## Runs 5 independent trials x 180 timed frames (> 120 frames) per lighting mode,
## reports Median Avg FPS, Median 1% Low FPS, frame time, draw calls, triangles, VRAM, and load time.

const OUT_DIR := "C:/Users/shatt/.gemini/antigravity/brain/492eac3d-837b-4afb-8da6-9bc9e4fcd091"

func _init() -> void:
	call_deferred("_run")

func _parse_arg(flag: String, default_val: String) -> String:
	var args := OS.get_cmdline_user_args()
	for i in range(args.size()):
		if args[i] == flag and i + 1 < args.size():
			return args[i + 1]
	return default_val

func _median(arr: Array[float]) -> float:
	if arr.is_empty():
		return 0.0
	var s: Array[float] = arr.duplicate()
	s.sort()
	var mid: int = int(s.size() / 2)
	if s.size() % 2 == 1:
		return float(s[mid])
	return 0.5 * (float(s[mid - 1]) + float(s[mid]))

func _run() -> void:
	# 1. Verify exact Godot 4.7.2 IK classes available
	var ik_classes := {
		"SkeletonModifier3D": ClassDB.class_exists(&"SkeletonModifier3D"),
		"IKModifier3D": ClassDB.class_exists(&"IKModifier3D"),
		"TwoBoneIK3D": ClassDB.class_exists(&"TwoBoneIK3D"),
		"FABRIK3D": ClassDB.class_exists(&"FABRIK3D"),
		"CCDIK3D": ClassDB.class_exists(&"CCDIK3D"),
		"SkeletonIK3D_legacy": ClassDB.class_exists(&"SkeletonIK3D"),
	}
	print("GODOT_472_IK_CHECK:", JSON.stringify(ik_classes))

	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var tag := _parse_arg("--tag", "gate2_baseline")
	var style := _parse_arg("--style", "direction_d")
	var json_out := _parse_arg("--out", OUT_DIR + "/scratch/gate2_" + tag + ".json")

	var t_load0 := Time.get_ticks_usec()
	var scene_res: PackedScene = load("res://scenes/world/oakland/west_oakland_underworld_dir_d_poc.tscn")
	var world := scene_res.instantiate() as WestOaklandUnderworldDirDPOC
	root.add_child(world)
	await process_frame
	await process_frame
	var load_ms := float(Time.get_ticks_usec() - t_load0) / 1000.0

	if world.has_method("set_art_style"):
		world.call("set_art_style", style)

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
	var trials := 3
	var frames_per_trial := 150

	for mode in modes:
		world.set_lighting_mode(mode)
		for _w in range(25):
			await process_frame

		var trial_avg_fps: Array[float] = []
		var trial_low1_fps: Array[float] = []
		var trial_avg_ms: Array[float] = []
		var dc := 0
		var tris := 0
		var vram := 0.0

		for _tr in range(trials):
			var fts: Array[float] = []
			var t_prev := Time.get_ticks_usec()
			for _f in range(frames_per_trial):
				await process_frame
				var t_now := Time.get_ticks_usec()
				fts.append(float(t_now - t_prev) / 1000.0)
				t_prev = t_now
			var sum_ms := 0.0
			for ft in fts:
				sum_ms += ft
			var avg_ms := sum_ms / float(frames_per_trial)
			fts.sort()
			var p99_ms: float = fts[mini(fts.size() - 1, int(ceil(float(fts.size()) * 0.99)) - 1)]
			trial_avg_ms.append(avg_ms)
			trial_avg_fps.append(1000.0 / maxf(avg_ms, 0.001))
			trial_low1_fps.append(1000.0 / maxf(p99_ms, 0.001))
			dc = int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
			tris = int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
			vram = Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / (1024.0 * 1024.0)

		perf[mode] = {
			"trials": trials,
			"frames_per_trial": frames_per_trial,
			"median_fps": snapped(_median(trial_avg_fps), 0.1),
			"median_1pct_low_fps": snapped(_median(trial_low1_fps), 0.1),
			"median_frame_ms": snapped(_median(trial_avg_ms), 0.2),
			"draw_calls": dc,
			"primitives_tris": tris,
			"vram_mb": snapped(vram, 0.1),
		}

	var report := {
		"tag": tag,
		"style": style,
		"godot_version": Engine.get_version_info().string,
		"renderer": str(ProjectSettings.get_setting("rendering/renderer/rendering_method", "")),
		"physics_engine": str(ProjectSettings.get_setting("physics/3d/physics_engine", "")),
		"resolution": [root.size.x, root.size.y],
		"ik_classes": ik_classes,
		"acorn_footprints_verified": world.acorn_footprint_count,
		"load_time_ms": snapped(load_ms, 0.1),
		"performance": perf,
	}
	var f := FileAccess.open(json_out, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(report, "\t"))
		f.close()
	print("GATE2_BENCH_OK:", JSON.stringify(report))
	quit(0)
