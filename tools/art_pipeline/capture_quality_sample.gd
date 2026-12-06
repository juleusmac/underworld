extends Node3D
## Capture & Benchmark Script for Visual-Quality Sample Revision 2.
## Captures matching camera angles for Wide, Commercial, Craftsman, Market Interior,
## Character Close-Up, and Vehicle Close-Up across Golden Hour and Rainy Night,
## and reports Avg FPS, 1% Low, Draw Calls, Triangle Count, and VRAM.

const OUT_DIR := "C:/Users/shatt/.gemini/antigravity/brain/492eac3d-837b-4afb-8da6-9bc9e4fcd091/"

var _sample: WestOaklandQualitySample = null
var _cam: Camera3D = null


func _ready() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	get_window().size = Vector2i(1280, 720)
	var ps: PackedScene = load("res://scenes/world/oakland/west_oakland_quality_sample.tscn")
	_sample = ps.instantiate() as WestOaklandQualitySample
	add_child(_sample)

	_cam = Camera3D.new()
	_cam.fov = 52.0
	_cam.near = 0.1
	_cam.far = 350.0
	add_child(_cam)
	_cam.make_current()

	call_deferred("_run_capture_and_bench")


func _wait_frames(n: int) -> void:
	for _i in range(n):
		await get_tree().process_frame


func _shoot(filename: String, pos: Vector3, look_at_pt: Vector3, fov: float = 52.0) -> void:
	_cam.fov = fov
	_cam.position = pos
	_cam.look_at(look_at_pt, Vector3.UP)
	await _wait_frames(8)
	var img: Image = get_viewport().get_texture().get_image()
	img.save_png(OUT_DIR + filename)
	print("CAPTURED: " + filename)


func _bench_mode(mode_name: String, cam_pos: Vector3, cam_target: Vector3) -> Dictionary:
	_sample.set_lighting_mode(mode_name)
	_cam.fov = 50.0
	_cam.position = cam_pos
	_cam.look_at(cam_target, Vector3.UP)
	await _wait_frames(15)
	var times: Array[float] = []
	var prev_us: int = Time.get_ticks_usec()
	for _i in range(90):
		await get_tree().process_frame
		var now_us: int = Time.get_ticks_usec()
		times.append(float(now_us - prev_us) / 1000.0)
		prev_us = now_us
	times.sort()
	var sum_ms: float = 0.0
	for t: float in times:
		sum_ms += t
	var avg_ms: float = sum_ms / float(times.size())
	var p99_ms: float = times[int(times.size() * 0.99)]
	var vram_mb: float = Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / (1024.0 * 1024.0)
	var draws: int = int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	var tris: int = int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	var res := {
		"mode": mode_name,
		"avg_fps": 1000.0 / max(avg_ms, 0.001),
		"low1_fps": 1000.0 / max(p99_ms, 0.001),
		"vram_mb": vram_mb,
		"draw_calls": draws,
		"tris": tris,
	}
	print("BENCH_R2_%s | avg_fps=%.1f | 1pct_low=%.1f | vram=%.1fMB | draws=%d | tris=%d" % [
		mode_name.to_upper(), res["avg_fps"], res["low1_fps"], res["vram_mb"], res["draw_calls"], res["tris"]
	])
	return res


func _run_capture_and_bench() -> void:
	await _wait_frames(12)

	# 1. GOLDEN HOUR MATCHING VIEWS
	_sample.set_lighting_mode("golden_hour")
	await _shoot("r2_wide_golden_hour.png", Vector3(-6.2, 2.55, 13.8), Vector3(4.5, 3.6, -4.0), 50.0)
	await _shoot("r2_commercial_golden_hour.png", Vector3(-1.5, 2.35, 9.6), Vector3(-1.5, 3.4, -1.2), 48.0)
	await _shoot("r2_craftsman_golden_hour.png", Vector3(13.8, 2.25, 8.8), Vector3(15.0, 3.5, -2.0), 48.0)
	# Character Close-Up (3/4 street-level hero portrait in relaxed arms-down streetwear!)
	await _shoot("r2_character_closeup_golden_hour.png", Vector3(-2.15, 1.38, 4.35), Vector3(-3.3, 1.08, 1.85), 42.0)
	# Vehicle Close-Up (3/4 front-side hero automotive shot catching golden reflections!)
	await _shoot("r2_vehicle_closeup_golden_hour.png", Vector3(1.45, 1.28, 9.15), Vector3(5.35, 0.72, 5.85), 42.0)

	# 2. RAINY NIGHT (CRIME NOIR) MATCHING VIEWS
	_sample.set_lighting_mode("rainy_night")
	await _shoot("r2_wide_rainy_night.png", Vector3(-6.2, 2.55, 13.8), Vector3(4.5, 3.6, -4.0), 50.0)
	await _shoot("r2_commercial_rainy_night.png", Vector3(-1.5, 2.35, 9.6), Vector3(-1.5, 3.4, -1.2), 48.0)
	await _shoot("r2_craftsman_rainy_night.png", Vector3(13.8, 2.25, 8.8), Vector3(15.0, 3.5, -2.0), 48.0)
	await _shoot("r2_character_closeup_rainy_night.png", Vector3(-2.15, 1.38, 4.35), Vector3(-3.3, 1.08, 1.85), 42.0)
	await _shoot("r2_vehicle_closeup_rainy_night.png", Vector3(1.45, 1.28, 9.15), Vector3(5.35, 0.72, 5.85), 42.0)

	# 3. MARKET INTERIOR MATCHING VIEW
	_sample.set_lighting_mode("golden_hour")
	var io: Vector3 = WestOaklandQualitySample.INTERIOR_ORIGIN
	await _shoot("r2_market_interior.png", io + Vector3(0.75, 1.56, 3.65), io + Vector3(-0.35, 1.38, -3.5), 58.0)

	# 4. REAL PERFORMANCE & VRAM BENCHMARKS ON IDENTICAL WIDE VIEW
	await _bench_mode("golden_hour", Vector3(-6.2, 2.55, 13.8), Vector3(4.5, 3.6, -4.0))
	await _bench_mode("rainy_night", Vector3(-6.2, 2.55, 13.8), Vector3(4.5, 3.6, -4.0))
	await _bench_mode("daytime", Vector3(-6.2, 2.55, 13.8), Vector3(4.5, 3.6, -4.0))

	print("REVISION2_CAPTURE_COMPLETE")
	get_tree().quit()
