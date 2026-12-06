extends SceneTree
## Quick 5-second ablation profiler to find the EXACT millisecond bottleneck on AMD Athlon 3050U + Radeon 512MB.
func _init() -> void:
	call_deferred("_run")

func _measure(label: String, n: int = 40) -> void:
	for _w in range(8):
		await process_frame
	var t0 := Time.get_ticks_usec()
	for _f in range(n):
		await process_frame
	var dt := float(Time.get_ticks_usec() - t0) / 1000.0
	var avg_ms := dt / float(n)
	var fps := 1000.0 / maxf(avg_ms, 0.001)
	var dc := int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	var tris := int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	print("ABLATION %s: %.1f FPS (%.1f ms) dc=%d tris=%d" % [label, fps, avg_ms, dc, tris])

func _run() -> void:
	var scene_res: PackedScene = load("res://scenes/world/oakland/west_oakland_underworld_dir_d_poc.tscn")
	var world := scene_res.instantiate() as WestOaklandUnderworldDirDPOC
	root.add_child(world)
	await process_frame
	await process_frame
	var cam := Camera3D.new()
	cam.fov = 58.0
	world.add_child(cam)
	cam.make_current()
	var py := world.sample_terrain_y(-1425.2, -31.5)
	cam.global_position = Vector3(-1426.0, py + 1.82, -27.4)
	cam.look_at(Vector3(-1422.5, py + 1.45, -46.0), Vector3.UP)

	world.set_lighting_mode("golden_hour")
	await _measure("1_baseline_golden")

	# Test A: Disable Sky3D cirrus clouds
	if world._sky3d != null:
		world._sky3d.set("clouds_enabled", false)
	await _measure("2_no_sky3d_clouds")

	# Test B: Hide both skinned characters
	if world.player_node != null:
		world.player_node.visible = false
	if world.pedestrian_node != null:
		world.pedestrian_node.visible = false
	await _measure("3_no_skinned_chars")

	# Test C: Disable directional sun shadows
	if world._sun != null:
		world._sun.shadow_enabled = false
	await _measure("4_no_sun_shadows")

	# Test D: Replace Sky3D with lightweight ProceduralSkyMaterial
	if world._sky3d != null:
		world._sky3d.visible = false
	if world._world_env != null and world._world_env.environment != null:
		var sky := Sky.new()
		var psm := ProceduralSkyMaterial.new()
		psm.sky_top_color = Color(0.22, 0.30, 0.48)
		psm.sky_horizon_color = Color(0.92, 0.56, 0.34)
		sky.sky_material = psm
		sky.radiance_size = Sky.RADIANCE_SIZE_32
		world._world_env.environment.sky = sky
	await _measure("5_procedural_sky")

	# Test E: Disable vsync
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	await _measure("6_vsync_off")

	quit(0)
