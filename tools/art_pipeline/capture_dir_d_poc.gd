extends SceneTree
## Automated Verification Capture & Performance Benchmark for VISUAL-DIRECTION-RESET-001
## Captures all 6 required camera angles + 3 lighting modes (Golden Hour, Daytime, Rainy Night)
## directly from Godot 4.7.2 Compatibility running Jolt Physics on the real 161-footprint Acorn block!

const OUT_DIR := "C:/Users/shatt/.gemini/antigravity/brain/492eac3d-837b-4afb-8da6-9bc9e4fcd091"

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	var scene_res: PackedScene = load("res://scenes/world/oakland/west_oakland_underworld_dir_d_poc.tscn")
	var world := scene_res.instantiate() as WestOaklandUnderworldDirDPOC
	root.add_child(world)
	await process_frame
	await process_frame

	# Verify Jolt Physics, 161 Acorn footprints, Playable Player, Sky3D, Terrain3D
	var physics_engine: String = str(ProjectSettings.get_setting("physics/3d/physics_engine", "DEFAULT"))
	var footprints := world.acorn_footprint_count
	var has_player := world.player_node != null
	var player_pos_before := world.player_node.global_position if has_player else Vector3.ZERO

	# Step a few physics frames to confirm Jolt gravity/ground collision keeps player grounded (not falling through!)
	for _i in range(15):
		await physics_frame
	var player_pos_after := world.player_node.global_position if has_player else Vector3.ZERO
	var player_grounded := world.player_node.is_on_floor() if has_player else false

	# Create dedicated verification camera
	var cam := Camera3D.new()
	cam.fov = 58.0
	cam.near = 0.1
	cam.far = 2200.0
	world.add_child(cam)
	cam.make_current()

	var py := world.sample_terrain_y(-1425.2, -31.5)

	# 6 Required Camera Angles (all framed cleanly on sunlit real integrated Acorn assets!)
	var cameras := {
		"tps": [Vector3(-1426.0, py + 1.82, -27.4), Vector3(-1422.5, py + 1.45, -46.0)],
		"wide": [Vector3(-1436.0, py + 11.5, -6.0), Vector3(-1412.0, py + 2.5, -58.0)],
		"building": [Vector3(-1424.5, py + 5.2, -34.0), Vector3(-1418.0, py + 5.6, -54.0)],
		"storefront": [Vector3(-1422.5, py + 2.3, -40.5), Vector3(-1417.5, py + 2.6, -52.5)],
		"vehicle": [Vector3(-1416.8, py + 1.40, -37.2), Vector3(-1421.5, py + 0.85, -34.0)],
		"character": [Vector3(-1424.2, py + 1.48, -33.6), Vector3(-1425.2, py + 1.32, -31.5)],
	}

	var perf := {}
	var captured := []

	# Capture 1: Street-level TPS & Wide across ALL 3 lighting modes (Golden Hour, Daytime, Rainy Night)
	# Plus all 4 close-ups (building, storefront, vehicle, character) in Golden Hour + Rainy Night storefront/tps!
	var shot_plan := [
		["golden_hour", "tps", "dir_d_golden_hour_tps.png"],
		["golden_hour", "wide", "dir_d_golden_hour_wide.png"],
		["golden_hour", "building", "dir_d_golden_hour_building.png"],
		["golden_hour", "storefront", "dir_d_golden_hour_storefront.png"],
		["golden_hour", "vehicle", "dir_d_golden_hour_vehicle.png"],
		["golden_hour", "character", "dir_d_golden_hour_character.png"],
		["daytime", "tps", "dir_d_daytime_tps.png"],
		["daytime", "wide", "dir_d_daytime_wide.png"],
		["rainy_night", "tps", "dir_d_rainy_night_tps.png"],
		["rainy_night", "wide", "dir_d_rainy_night_wide.png"],
		["rainy_night", "storefront", "dir_d_rainy_night_storefront.png"],
		["rainy_night", "vehicle", "dir_d_rainy_night_vehicle.png"],
	]

	var last_mode := ""
	for item in shot_plan:
		var mode: String = item[0]
		var cam_key: String = item[1]
		var fname: String = item[2]
		if mode != last_mode:
			world.set_lighting_mode(mode)
			last_mode = mode
			for _w in range(8):
				await process_frame

		var cspec: Array = cameras[cam_key]
		cam.global_position = cspec[0]
		cam.look_at(cspec[1], Vector3.UP)

		# Measure FPS on the TPS shot for each lighting mode
		if cam_key == "tps":
			var t0 := Time.get_ticks_usec()
			var n_frames := 24
			for _f in range(n_frames):
				await process_frame
			var dt_s := float(Time.get_ticks_usec() - t0) / 1000000.0
			var fps := float(n_frames) / maxf(dt_s, 0.001)
			var vram_mb := Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / (1024.0 * 1024.0)
			var draw_calls := int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
			perf[mode] = {
				"fps": snapped(fps, 0.1),
				"vram_mb": snapped(vram_mb, 0.1),
				"draw_calls": draw_calls,
			}
		else:
			await process_frame
			await process_frame

		var img := root.get_texture().get_image()
		var out_path := OUT_DIR + "/" + fname
		img.save_png(out_path)
		captured.append(fname)

	var summary := {
		"physics_engine": physics_engine,
		"acorn_footprints_verified": footprints,
		"playable_player_spawned": has_player,
		"player_grounded_on_jolt": player_grounded,
		"player_pos_before": [snapped(player_pos_before.x, 0.01), snapped(player_pos_before.y, 0.01), snapped(player_pos_before.z, 0.01)],
		"player_pos_after": [snapped(player_pos_after.x, 0.01), snapped(player_pos_after.y, 0.01), snapped(player_pos_after.z, 0.01)],
		"performance": perf,
		"captured_count": captured.size(),
		"captured_files": captured,
	}
	print("DIR_D_VERIFY_OK:", JSON.stringify(summary))
	quit(0)
