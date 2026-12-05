extends SceneTree
## Automated Verification & Performance Telemetry Suite for
## Phase 4 M3 Visual Quality Prototype (Block_0_0 — Cinematic Urban Realism).
##
## Runs safely in BOTH `--headless` (inside validate_headless.ps1) AND live GPU
## `--rendering-driver opengl3 --rendering-method gl_compatibility` to measure
## genuine draw calls, primitive counts, VRAM, FPS, asset counts, Day/Night switching,
## collision isolation, player traversal, and server 30 Hz simulation impact.

var _failures: Array[String] = []


func _init() -> void:
	call_deferred("_run")


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)
		printerr("FAIL: %s" % msg)


func _collect_visual_nodes(node: Node, out_list: Array[String]) -> void:
	if node is VisualInstance3D or node is Light3D or node is WorldEnvironment or node is Camera3D:
		out_list.append("%s (%s)" % [node.name, node.get_class()])
	for ch: Node in node.get_children():
		_collect_visual_nodes(ch, out_list)


func _count_collision_shapes(node: Node) -> int:
	var n := 1 if (node is CollisionShape3D and (node as CollisionShape3D).shape != null) else 0
	for ch: Node in node.get_children():
		n += _count_collision_shapes(ch)
	return n


func _step_frames(n: int) -> void:
	for _i: int in range(n):
		await process_frame


func _step_physics(n: int) -> void:
	for _i: int in range(n):
		await physics_frame


func _run() -> void:
	print("=== Test Phase 4 Milestone 3: Block_0_0 Visual Quality Prototype & Telemetry ===")

	# 1. Verify Headless Collision Isolation (0 visuals/lights/cameras/environments)
	var col_packed := load("res://scenes/world/oakland/oakland_block_collision.tscn") as PackedScene
	_assert(col_packed != null, "oakland_block_collision.tscn must load")
	var col_inst := col_packed.instantiate() as Node3D
	_assert(col_inst != null, "oakland_block_collision.tscn must instantiate")
	var bad_vis: Array[String] = []
	_collect_visual_nodes(col_inst, bad_vis)
	_assert(bad_vis.is_empty(), "Headless collision shell must stay 100%% visual-free (found: %s)" % [", ".join(bad_vis)])
	var col_shapes := _count_collision_shapes(col_inst)
	print("INFO: M3 Collision shell complexity = %d shapes across 4 StaticBody3D groups (0 visual nodes)" % col_shapes)
	_assert(col_shapes >= 40 and col_shapes <= 80, "Expected bounded Block_0_0 collision shape count (got %d)" % col_shapes)
	col_inst.free()

	# 2. Verify Texture Memory Footprint on Disk & Uncompressed RGBA + Mipmap Estimate
	var tex_dir := ProjectSettings.globalize_path("res://assets/textures/oakland_m3")
	var da := DirAccess.open(tex_dir)
	_assert(da != null, "Missing res://assets/textures/oakland_m3 texture directory")
	var tex_count := 0
	var tex_disk_bytes := 0
	var tex_rgba_bytes := 0
	if da != null:
		da.list_dir_begin()
		var fn := da.get_next()
		while not fn.is_empty():
			if not da.current_is_dir() and fn.ends_with(".png"):
				tex_count += 1
				var full := tex_dir.path_join(fn)
				var f := FileAccess.open(full, FileAccess.READ)
				if f != null:
					tex_disk_bytes += f.get_length()
					f.close()
				var img := Image.load_from_file(full)
				if img != null:
					tex_rgba_bytes += img.get_width() * img.get_height() * 4
			fn = da.get_next()
		da.list_dir_end()
	var tex_rgba_mip_mb := float(tex_rgba_bytes) * 1.3333 / (1024.0 * 1024.0)
	var vram_import_ok := 0
	var mipmap_import_ok := 0
	var da_imp := DirAccess.open(tex_dir)
	if da_imp != null:
		da_imp.list_dir_begin()
		var ifn := da_imp.get_next()
		while not ifn.is_empty():
			if not da_imp.current_is_dir() and ifn.ends_with(".png.import"):
				var imp_txt := FileAccess.get_file_as_string(tex_dir.path_join(ifn))
				if imp_txt.find("compress/mode=2") != -1 and imp_txt.find("\"vram_texture\": true") != -1:
					vram_import_ok += 1
				if imp_txt.find("mipmaps/generate=true") != -1:
					mipmap_import_ok += 1
			ifn = da_imp.get_next()
		da_imp.list_dir_end()
	print("INFO: M3 Textures = %d PNG files, disk=%.2f MiB, uncompressed RGBA+mips=~%.2f MiB, vram_compressed=%d/%d, mipmaps=%d/%d" % [
		tex_count, float(tex_disk_bytes) / (1024.0 * 1024.0), tex_rgba_mip_mb, vram_import_ok, tex_count, mipmap_import_ok, tex_count
	])
	_assert(tex_count >= 30, "Expected >= 30 PBR textures in assets/textures/oakland_m3 (got %d)" % tex_count)
	_assert(vram_import_ok == tex_count, "All M3 textures must be VRAM-compressed (.s3tc.ctex, got %d/%d)" % [vram_import_ok, tex_count])
	_assert(mipmap_import_ok == tex_count, "All M3 textures must generate GPU mipmaps (got %d/%d)" % [mipmap_import_ok, tex_count])

	# 3. Verify Upgraded Modern M3 Modules Load & Measure Block Load / Unload Performance
	for mod_name: String in [
		"oakland_streetlight.tscn", "oakland_street_sign.tscn",
		"oakland_parked_sedan_black.tscn", "oakland_parked_sedan_maroon.tscn",
		"oakland_parked_sedan_navy.tscn", "oakland_parked_sedan_olive.tscn",
		"oakland_hydrant.tscn", "oakland_bench.tscn", "oakland_trash_bin.tscn",
		"oakland_crate_cluster.tscn", "oakland_traffic_signal.tscn",
		"oakland_street_tree.tscn", "oakland_bus_shelter.tscn", "oakland_utility_box.tscn"
	]:
		var mp := "res://scenes/world/oakland/modules/%s" % mod_name
		var ps := load(mp) as PackedScene
		_assert(ps != null, "Failed loading M3 module scene: %s" % mp)

	var t_load0 := Time.get_ticks_usec()
	var world_packed := load("res://scenes/world/oakland/oakland_world.tscn") as PackedScene
	var world_inst := world_packed.instantiate() as Node3D
	root.add_child(world_inst)
	await _step_frames(2)
	var world_load_ms := float(Time.get_ticks_usec() - t_load0) / 1000.0

	# Count MeshInstances, unique Mesh resources, surfaces, Materials, and Lights inside Block_0_0
	var mesh_nodes := world_inst.find_children("*", "MeshInstance3D", true, false)
	var unique_meshes := {}
	var unique_mats := {}
	var surface_count := 0
	for mn: Node in mesh_nodes:
		var mi := mn as MeshInstance3D
		if mi != null and mi.mesh != null:
			unique_meshes[mi.mesh.get_rid()] = true
			var sc := mi.mesh.get_surface_count()
			surface_count += sc
			for s_idx: int in range(sc):
				var mat := mi.get_active_material(s_idx)
				if mat != null:
					unique_mats[mat.get_rid()] = true
	var omni_nodes := world_inst.find_children("*", "OmniLight3D", true, false)
	var dir_nodes := world_inst.find_children("*", "DirectionalLight3D", true, false)
	var occ_nodes := world_inst.find_children("*", "OccluderInstance3D", true, false)
	var struct_shadow_cnt := 0
	var detail_noshadow_cnt := 0
	for mn_c: Node in mesh_nodes:
		var mi_c := mn_c as MeshInstance3D
		if mi_c == null:
			continue
		if mi_c.name == "StructureMesh" and mi_c.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON:
			struct_shadow_cnt += 1
		elif mi_c.name == "FacadeDetailMesh" and mi_c.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			detail_noshadow_cnt += 1
	print("INFO: Block_0_0 Inventory: load_ms=%.2f ms, MeshInstances=%d, UniqueMeshes=%d, SurfaceDraws=%d, UniqueMaterials=%d, OmniLights=%d, DirLights=%d, Occluders=%d, StructureShadow=%d, DetailNoShadow=%d" % [
		world_load_ms, mesh_nodes.size(), unique_meshes.size(), surface_count, unique_mats.size(), omni_nodes.size(), dir_nodes.size(), occ_nodes.size(), struct_shadow_cnt, detail_noshadow_cnt
	])
	_assert(unique_mats.size() >= 18 and unique_mats.size() <= 64, "Expected shared PBR material pool 18..64 (got %d)" % unique_mats.size())
	_assert(omni_nodes.size() <= 16, "Keep OmniLight3D budget <= 16 per block for Compatibility FPS (got %d)" % omni_nodes.size())
	_assert(occ_nodes.size() >= 11, "Expected >= 11 BuildingOccluder BoxOccluder3D volumes in Block_0_0 (got %d)" % occ_nodes.size())
	_assert(struct_shadow_cnt == 11 and detail_noshadow_cnt == 11, "Expected 11 split StructureMesh (shadow) + 11 FacadeDetailMesh (no shadow)")

	# 4. Verify Day <-> Night Lighting & Window Illumination Switching
	var vctrl := world_inst.get_node_or_null("M3VisualController") as OaklandBlockVisualController
	_assert(vctrl != null, "OaklandWorld must contain M3VisualController")
	if vctrl != null:
		vctrl.set_time_of_day("day")
		_assert(vctrl.get_time_of_day() == "day", "VisualController must report day")
		var win_mat := load("res://assets/materials/oakland/window_warm.tres") as StandardMaterial3D
		_assert(win_mat != null and not win_mat.emission_enabled, "Daytime upper window emission should be OFF for realistic reflective glass")
		var any_lamp_on_day := false
		for on_n: Node in omni_nodes:
			if (on_n as OmniLight3D).visible:
				any_lamp_on_day = true
		_assert(not any_lamp_on_day, "Daytime streetlights/storefront pools must be OFF")

		vctrl.set_time_of_day("night")
		_assert(vctrl.get_time_of_day() == "night", "VisualController must report night")
		_assert(win_mat != null and win_mat.emission_enabled and win_mat.emission_energy_multiplier >= 1.5, "Nighttime window emission must illuminate warmly")
		var active_night_lights := 0
		for on_n: Node in omni_nodes:
			if (on_n as OmniLight3D).visible:
				active_night_lights += 1
		_assert(active_night_lights >= 8, "Expected >= 8 illuminated OmniLight3D pools at night (got %d)" % active_night_lights)
		print("INFO: Day/Night toggle verified (active night OmniLights=%d, window emission=%.2f)" % [active_night_lights, win_mat.emission_energy_multiplier])
		vctrl.set_time_of_day("day")

	# Measure Block Unload Time
	var t_un0 := Time.get_ticks_usec()
	world_inst.get_parent().remove_child(world_inst)
	world_inst.free()
	var world_unload_ms := float(Time.get_ticks_usec() - t_un0) / 1000.0
	print("INFO: Block_0_0 M3 unload time = %.2f ms" % world_unload_ms)

	# 5. Live Dev Preview + Player Controller Movement + GPU Performance Telemetry (gl_compatibility when non-headless)
	var prev_packed := load("res://scenes/world/oakland/oakland_dev_preview.tscn") as PackedScene
	_assert(prev_packed != null, "oakland_dev_preview.tscn must load cleanly")
	var prev_inst := prev_packed.instantiate() as OaklandDevPreviewController
	root.add_child(prev_inst)
	await _step_physics(4)
	var player := prev_inst.get_node_or_null("Player") as PlayerController
	_assert(player != null, "Preview must mount PlayerController")

	# Warm up GPU shaders cleanly before steady-state frame timing
	await _step_frames(20)

	var start_pos := player.global_position
	Input.action_press("move_forward")
	Input.action_press("sprint")
	var frame_samples_ms: Array[float] = []
	for _f: int in range(60):
		var tf0 := Time.get_ticks_usec()
		await process_frame
		frame_samples_ms.append(float(Time.get_ticks_usec() - tf0) / 1000.0)
	# Ensure deterministic physics travel regardless of high uncapped GPU FPS (e.g. 125+ FPS)
	await _step_physics(25)
	Input.action_release("sprint")
	Input.action_release("move_forward")
	await _step_physics(5)
	_assert(player.global_position.z < start_pos.z - 2.5, "Player must sprint cleanly inside M3 Block_0_0 (start=%s end=%s)" % [start_pos, player.global_position])

	# Verify render telemetry cleanly (real OpenGL Compatibility GPU metrics when non-headless!)
	var total_f := 0.0
	for ms: float in frame_samples_ms:
		total_f += ms
	frame_samples_ms.sort()
	var avg_frame_ms := total_f / float(frame_samples_ms.size())
	var p50_frame_ms := frame_samples_ms[frame_samples_ms.size() / 2]
	var max_frame_ms := frame_samples_ms[frame_samples_ms.size() - 1]
	var fps_est := 1000.0 / maxf(avg_frame_ms, 0.001)
	var draw_calls := int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	var primitives := int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	var vram_mb := Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / (1024.0 * 1024.0)
	var objs_in_frame := int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME))
	var vp := root.get_viewport()
	print("RENDER_BENCHMARK DAY (driver=%s, occ=%s, 60 steady frames): p50=%.2f ms, avg=%.2f ms (est=%.1f FPS), max=%.2f ms, draw_calls=%d, primitives=%d, visible_objects=%d, vram=%.2f MiB" % [
		DisplayServer.get_name(), str(vp.use_occlusion_culling) if vp != null else "false", p50_frame_ms, avg_frame_ms, fps_est, max_frame_ms, draw_calls, primitives, objs_in_frame, vram_mb
	])

	var prev_vctrl := prev_inst.get_node_or_null("OaklandWorld/M3VisualController") as OaklandBlockVisualController
	if prev_vctrl != null:
		prev_vctrl.set_time_of_day("night")
		await _step_frames(10)
		var night_samples: Array[float] = []
		for _f: int in range(30):
			var tn0 := Time.get_ticks_usec()
			await process_frame
			night_samples.append(float(Time.get_ticks_usec() - tn0) / 1000.0)
		var nt := 0.0
		for nms: float in night_samples:
			nt += nms
		night_samples.sort()
		var n_avg := nt / float(night_samples.size())
		var n_p50 := night_samples[night_samples.size() / 2]
		var n_draws := int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		print("RENDER_BENCHMARK NIGHT (driver=%s, 30 steady frames): p50=%.2f ms, avg=%.2f ms (est=%.1f FPS), draw_calls=%d" % [
			DisplayServer.get_name(), n_p50, n_avg, 1000.0 / maxf(n_avg, 0.001), n_draws
		])

	if DisplayServer.get_name() != "headless":
		_assert(draw_calls > 0 and draw_calls < 650, "Compatibility draw calls for M3 Block_0_0 must remain batched (< 650, got %d)" % draw_calls)

	prev_inst.get_parent().remove_child(prev_inst)
	prev_inst.free()

	# 6. Verify Server Impact (CitySimWorld("oakland") ignores visuals & runs N/S/W/E seams cleanly)
	var orig_tps := Engine.physics_ticks_per_second
	Engine.physics_ticks_per_second = SimProtocol.SIM_TICK_HZ
	var sim_world := CitySimWorld.new("oakland")
	root.add_child(sim_world)
	await _step_physics(2)
	var srv_vis: Array[String] = []
	_collect_visual_nodes(sim_world, srv_vis)
	_assert(srv_vis.is_empty(), "Headless CitySimWorld must contain ZERO M3 visuals (found: %s)" % [", ".join(srv_vis)])
	sim_world.spawn_actor(9001, 9001, "SeamVerifier", Vector3(0.0, 0.05, -52.0), 0.0, 1000)
	await _step_physics(2)
	var step_us_total := 0
	for tk: int in range(60):
		var sm := 1000 + (tk + 1) * 34
		sim_world.queue_input(9001, {"seq": tk + 2, "move_axes": Vector2(0.0, -1.0), "cam_yaw": 0.0, "buttons": SimProtocol.BTN_SPRINT}, sm)
		sim_world.step_simulation(SimProtocol.SIM_TICK_DT, {}, sm)
		step_us_total += int(sim_world.get_performance_stats()["last_step_total_usec"])
		await _step_physics(1)
	var end_body := (sim_world._actors[9001] as Dictionary)["body"] as CharacterBody3D
	_assert(end_body.global_position.z <= -65.0 and end_body.is_on_floor(), "Block_0_0 North seam crossing in CitySimWorld failed (pos=%s)" % [end_body.global_position])
	print("INFO: Server CitySimWorld check passed (avg_step=%.3f ms, North seam pos=%s, server visual nodes=0)" % [
		float(step_us_total) / 60.0 / 1000.0, end_body.global_position
	])
	sim_world.clear_all_actors()
	sim_world.get_parent().remove_child(sim_world)
	sim_world.free()
	Engine.physics_ticks_per_second = orig_tps

	# 7. Verify Modern-Day Baseline (No 1929 vehicle/cobble placeholders remaining in generated block scene)
	var block_txt := FileAccess.get_file_as_string("res://scenes/world/oakland/oakland_block.tscn")
	_assert(block_txt.find("1929 Vintage") == -1, "Modern M3 scene must not retain 1929 vintage placeholders")

	await _step_frames(1)
	if _failures.is_empty():
		print("PASS: All Phase 4 Milestone 3 Visual Quality Prototype checks passed!")
		quit(0)
	else:
		printerr("FAIL COUNT: %d" % _failures.size())
		quit(1)
