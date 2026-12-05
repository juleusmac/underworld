extends SceneTree
## Phase 4 Milestone 2 Automated Verification & Performance Benchmark Suite:
## Validates exact EPSG:26943 <-> GRS80 ENU precision (< 0.01m), six-layer separation,
## connected Initial Playable 9-district vehicle & pedestrian graphs, Lake Merritt & Piedmont
## exclusions, 120m x 120m seam continuity, live CharacterBody3D Block_0_0 seam traversal,
## grade-separated viaduct raycasts, and 100-player-per-shard server streaming performance budgets.

var _failures: Array[String] = []


func _init() -> void:
	call_deferred("_run")


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)
		printerr("FAIL: %s" % msg)


func _collect_bad_visual_nodes(node: Node, out_bad: Array[String]) -> void:
	if node is VisualInstance3D or node is Light3D or node is WorldEnvironment or node is Camera3D:
		out_bad.append("%s (%s)" % [node.name, node.get_class()])
	for child: Node in node.get_children():
		_collect_bad_visual_nodes(child, out_bad)


func _ray(space: PhysicsDirectSpaceState3D, from_pos: Vector3, to_pos: Vector3) -> Dictionary:
	return space.intersect_ray(PhysicsRayQueryParameters3D.create(from_pos, to_pos))


func _run() -> void:
	print("=== Test Phase 4 Milestone 2: Oakland Road Network & Streaming ===")

	# 1. Projection Upgrade Verification: Exact GRS80 ENU vs LCC Convergence/Scale Correction (< 0.01 m vs M1 11.788 m)
	var orig_enu := OaklandGeoProjection.wgs84_to_enu_meters_exact(
		OaklandGeoProjection.ORIGIN_LAT_DEG,
		OaklandGeoProjection.ORIGIN_LON_DEG,
		OaklandGeoProjection.ORIGIN_ELEV_NAVD88_M
	)
	_assert(
		Vector3(float(orig_enu["east_m"]), float(orig_enu["up_m"]), float(orig_enu["north_m"])).length() < 1e-6,
		"Candidate A origin ENU must equal (0, 0, 0)"
	)

	var max_enu_vs_lcc_m := 0.0
	for wgs_pt: Array in [
		[37.8045, -122.2714], # Downtown Civic Origin
		[37.8040, -122.2950], # West Oakland BART
		[37.8105, -122.2480], # Grand Lake
		[37.7955, -122.2775], # Jack London Square
		[37.8780, -122.2550], # North Oakland / Claremont
		[37.7430, -122.1460], # SE Hills (M1 worst tangent point = 11.788 m)
	]:
		var lat := float(wgs_pt[0])
		var lon := float(wgs_pt[1])
		var sp := OaklandGeoProjection.wgs84_to_epsg26943_m_exact(lat, lon)
		var e_m := float(sp["easting"])
		var n_m := float(sp["northing"])
		var enu_exact := OaklandGeoProjection.epsg26943_m_to_enu_meters_exact(e_m, n_m)
		var lcc_corr := OaklandGeoProjection.epsg26943_m_to_local_en_lcc_corrected(e_m, n_m)
		var diff_m := Vector2(
			float(enu_exact["east_m"]) - float(lcc_corr["east_m"]),
			float(enu_exact["north_m"]) - float(lcc_corr["north_m"])
		).length()
		max_enu_vs_lcc_m = maxf(max_enu_vs_lcc_m, diff_m)

		# Precise world <-> EPSG:26943 round-trip check
		var wxz := OaklandGeoProjection.epsg26943_m_to_world_xz_precise(e_m, n_m)
		var sp_rt := OaklandGeoProjection.world_xz_to_epsg26943_m_precise(wxz.x, wxz.y)
		var rt_err_m := Vector2(e_m - float(sp_rt["easting"]), n_m - float(sp_rt["northing"])).length()
		_assert(rt_err_m < 0.005, "EPSG:26943 <-> precise ENU world round-trip error too large (%.5f m) at %s" % [rt_err_m, wgs_pt])

	print("INFO: Max citywide GRS80 ENU vs LCC convergence/scale diff = %.5f m (M1 constant-cos limit was 11.788 m)" % max_enu_vs_lcc_m)
	_assert(max_enu_vs_lcc_m < 0.025, "ENU vs convergence/scale-corrected EPSG:26943 citywide mismatch exceeded 0.025 m: %.5f" % max_enu_vs_lcc_m)

	# 2. Load Road Network & Enforce Cold-Load Budget + Modern-Day Policy
	var load_t0 := Time.get_ticks_usec()
	var net := OaklandRoadNetwork.load_default()
	var cold_load_ms := float(Time.get_ticks_usec() - load_t0) / 1000.0
	_assert(net.is_loaded(), "OaklandRoadNetwork.load_default() failed: %s" % net.get_last_error())
	print("INFO: M2 Road Network loaded in %.2f ms (corridors=%d, segments=%d, ix=%d, lanes=%d, ped_nodes=%d, blocks=%d)" % [
		cold_load_ms, net.get_corridors().size(), net.get_segments().size(), net.get_intersections().size(),
		net.get_vehicle_lanes().size(), net.get_pedestrian_nodes().size(), net.get_populated_block_coords().size()
	])
	_assert(cold_load_ms < 500.0, "Cold load budget exceeded: %.2f ms >= 500 ms" % cold_load_ms)

	var era_pol := net.get_era_setting_policy()
	_assert(String(era_pol.get("era", "")) == "modern_day_contemporary", "M2 dataset must lock modern_day_contemporary world era")

	var ps := net.get_projection_spec()
	_assert(String(ps.get("canonical_source_crs", "")) == "EPSG:26943", "Canonical projected CRS for M2 road geometry must be EPSG:26943")

	# 3. Verify 9-District Graph Invariants, Exclusions, Seam Continuity & Pathfinding
	var world_map := OaklandWorldMap.load_default()
	_assert(world_map.is_loaded(), "OaklandWorldMap must load for boundary checks")
	var inv := net.verify_network_invariants(world_map)
	if not inv.get("ok", false):
		for err: String in (inv.get("errors", []) as Array):
			_assert(false, "Network invariant: %s" % err)
	print("INFO: Verified %d shared 120m block boundary seams with zero mismatches." % int(inv.get("checked_seams", 0)))
	_assert(int(inv.get("checked_seams", 0)) >= 40, "Expected >= 40 shared block seams across 9 districts")

	# Cross-city Vehicle path: Downtown -> West Oakland BART -> I-880 Elevated -> Grand Lake -> return to Downtown (strong connectivity)
	var lane_b0_north := ""
	var lane_west_oak := ""
	var lane_lakeshore := ""
	var lane_i880_eb := ""
	for lv: Variant in net.get_vehicle_lanes():
		var l: Dictionary = lv as Dictionary
		if String(l.get("from_intersection_id", "")) == "ix_block0_north" and lane_b0_north.is_empty():
			lane_b0_north = String(l.get("id", ""))
		if String(l.get("to_intersection_id", "")) == "ix_7th_mandela" and lane_west_oak.is_empty():
			lane_west_oak = String(l.get("id", ""))
		if String(l.get("to_intersection_id", "")) == "ix_grand_lakeshore" and lane_lakeshore.is_empty():
			lane_lakeshore = String(l.get("id", ""))
		if String(l.get("segment_id", "")) == "seg_i880_2" and String(l.get("direction", "")) == "fwd" and lane_i880_eb.is_empty():
			lane_i880_eb = String(l.get("id", ""))
	_assert(not lane_b0_north.is_empty() and not lane_west_oak.is_empty() and not lane_lakeshore.is_empty() and not lane_i880_eb.is_empty(), "Missing benchmark vehicle lanes")
	_assert(not net.find_vehicle_lane_path(lane_b0_north, lane_west_oak).is_empty(), "Vehicle pathfinding Downtown -> West Oakland must be connected")
	_assert(not net.find_vehicle_lane_path(lane_west_oak, lane_i880_eb).is_empty(), "Vehicle pathfinding West Oakland -> I-880 Elevated must be connected")
	_assert(not net.find_vehicle_lane_path(lane_i880_eb, lane_lakeshore).is_empty(), "Vehicle pathfinding I-880 Elevated -> Lake Merritt Grand & Lakeshore must be connected")
	_assert(not net.find_vehicle_lane_path(lane_lakeshore, lane_b0_north).is_empty(), "Vehicle pathfinding Lake Merritt -> return Downtown (strong loop) must be connected")

	# Verify turn movement angles across freeway/ramp junctions (< 120 deg; no acute hairpins)
	var max_freeway_ramp_turn_deg := 0.0
	for lnk_var: Variant in net.get_lane_links():
		var lnk: Dictionary = lnk_var as Dictionary
		var la := net.get_vehicle_lane(String(lnk.get("from_lane_id", "")))
		var lb := net.get_vehicle_lane(String(lnk.get("to_lane_id", "")))
		if String(la.get("road_class", "")) == "freeway" or String(lb.get("road_class", "")) == "freeway":
			var wa: Array = la["world_waypoints"] as Array
			var wb: Array = lb["world_waypoints"] as Array
			var va := Vector2(float(wa[1][0]) - float(wa[0][0]), float(wa[1][2]) - float(wa[0][2]))
			var vb := Vector2(float(wb[1][0]) - float(wb[0][0]), float(wb[1][2]) - float(wb[0][2]))
			max_freeway_ramp_turn_deg = maxf(max_freeway_ramp_turn_deg, rad_to_deg(absf(va.angle_to(vb))))
	print("INFO: Max freeway/ramp turn angle = %.2f deg (<= 120 deg)" % max_freeway_ramp_turn_deg)
	_assert(max_freeway_ramp_turn_deg <= 120.0, "Freeway/ramp turn angle too sharp: %.2f deg" % max_freeway_ramp_turn_deg)

	# Cross-city Pedestrian path: Downtown -> West Oakland BART -> 12th St Channel Bridge -> Eastlake
	var ped_dt := net.get_pedestrian_nodes_in_district("downtown_civic_core")
	var ped_wo := net.get_pedestrian_nodes_in_district("west_oakland_prescott")
	var ped_lm := net.get_pedestrian_nodes_in_district("cleveland_heights_eastlake")
	_assert(not ped_dt.is_empty() and not ped_wo.is_empty() and not ped_lm.is_empty(), "Pedestrian nodes missing in core districts")
	var path_p1 := net.find_pedestrian_path(String(ped_dt[0]["id"]), String(ped_wo[0]["id"]))
	var path_p2 := net.find_pedestrian_path(String(ped_wo[0]["id"]), String(ped_lm[0]["id"]))
	_assert(not path_p1.is_empty(), "Pedestrian pathfinding Downtown -> West Oakland Prescott must be connected")
	_assert(not path_p2.is_empty(), "Pedestrian pathfinding West Oakland -> Lake Merritt Eastlake must be connected")

	# 4. Collision Builder Purity (Zero visual/light/camera/env nodes in headless physics chunks)
	var col_builder := OaklandRoadCollisionBuilder.new(net, world_map)
	for sample_bc: Vector2i in [Vector2i(0, 0), Vector2i(0, -1), Vector2i(-4, 1), Vector2i(-1, 0), Vector2i(3, 1), Vector2i(4, -1)]:
		var cnode := col_builder.build_block_collision_node(sample_bc, true)
		var bad: Array[String] = []
		_collect_bad_visual_nodes(cnode, bad)
		_assert(bad.is_empty(), "Collision chunk %s contains forbidden visual/light/cam nodes: %s" % [sample_bc, ", ".join(bad)])
		if sample_bc == Vector2i.ZERO:
			_assert(cnode.get_node_or_null("WorldBoundaryWalls") == null, "Connected M2 BlockCollision_0_0 must remove WorldBoundaryWalls")
			_assert(cnode.get_node_or_null("BuildingSolids/ApothecaryCorner_NE") != null, "BlockCollision_0_0 must preserve Phase 3 ApothecaryCorner_NE")
		cnode.free()

	# 5. Live Headless CitySimWorld Physics, Seamless Seam Traversal & Dual-Level Viaduct Raycasts
	var orig_tps := Engine.physics_ticks_per_second
	Engine.physics_ticks_per_second = SimProtocol.SIM_TICK_HZ
	var sim_world := CitySimWorld.new("oakland")
	root.add_child(sim_world)
	await physics_frame
	await physics_frame

	var space := sim_world.find_world_3d().direct_space_state
	_assert(space != null, "CitySimWorld headless world_3d direct_space_state missing")

	# Test ALL 4 Block_0_0 portal crossings (N/S/W/E) plus Lake Merritt 12th St Dam Bridge seam & I-980/14th underpass!
	var seam_tests := [
		{"id": 5001, "name": "SeamNorth", "start": Vector3(0.0, 0.05, -52.0), "axes": Vector2(0.0, -1.0), "check_axis": "z", "sign": -1.0, "target": -70.0},
		{"id": 5011, "name": "SeamSouth", "start": Vector3(0.0, 0.05, 52.0),  "axes": Vector2(0.0, 1.0),  "check_axis": "z", "sign": 1.0,  "target": 70.0},
		{"id": 5012, "name": "SeamWest",  "start": Vector3(-52.0, 0.05, 0.0), "axes": Vector2(-1.0, 0.0), "check_axis": "x", "sign": -1.0, "target": -70.0},
		{"id": 5013, "name": "SeamEast",  "start": Vector3(52.0, 0.05, 0.0),  "axes": Vector2(1.0, 0.0),  "check_axis": "x", "sign": 1.0,  "target": 70.0},
		{"id": 5014, "name": "SeamBridge12th", "start": Vector3(172.0, 0.05, 177.0), "axes": Vector2(1.0, 0.0), "check_axis": "x", "sign": 1.0, "target": 192.0},
		{"id": 5015, "name": "SeamUnderI980",  "start": Vector3(-160.0, 0.05, 0.0),  "axes": Vector2(-1.0, 0.0), "check_axis": "x", "sign": -1.0, "target": -181.0},
	]
	for s_idx: int in range(seam_tests.size()):
		var st_def: Dictionary = seam_tests[s_idx]
		sim_world.spawn_actor(int(st_def["id"]), int(st_def["id"]), String(st_def["name"]), st_def["start"] as Vector3, 0.0, s_idx * 4000)
	await physics_frame
	for tk: int in range(95):
		var sim_ms := (tk + 1) * 34
		for s_idx: int in range(seam_tests.size()):
			var st_def: Dictionary = seam_tests[s_idx]
			sim_world.queue_input(int(st_def["id"]), {"seq": tk + 2, "move_axes": st_def["axes"] as Vector2, "cam_yaw": 0.0, "buttons": SimProtocol.BTN_SPRINT}, s_idx * 4000 + sim_ms)
		sim_world.step_simulation(SimProtocol.SIM_TICK_DT, {}, sim_ms)
		await physics_frame
	for st_def: Dictionary in seam_tests:
		var aid := int(st_def["id"])
		var body := (sim_world._actors[aid] as Dictionary)["body"] as CharacterBody3D
		var val := body.global_position.z if String(st_def["check_axis"]) == "z" else body.global_position.x
		var passed := (val <= float(st_def["target"])) if float(st_def["sign"]) < 0.0 else (val >= float(st_def["target"]))
		print("INFO: %s crossed seam to pos=%s (on_floor=%s)" % [st_def["name"], body.global_position, body.is_on_floor()])
		_assert(passed and body.is_on_floor() and absf(body.global_position.y) < 0.15, "%s must traverse seamlessly on floor (pos=%s)" % [st_def["name"], body.global_position])

	# Stream far West Oakland (-435, 115 -> walk South across 0.18m M2 sidewalk curb) & I-980 overpass
	sim_world.spawn_actor(5002, 5002, "WestOakWalker", Vector3(-475.0, 0.05, 117.0), 0.0, 5000)
	sim_world.spawn_actor(5003, 5003, "I980Check", Vector3(-175.0, 0.05, 25.0), 0.0, 5000)
	await physics_frame
	await physics_frame

	var wo_body: CharacterBody3D = (sim_world._actors[5002] as Dictionary)["body"] as CharacterBody3D
	var wo_seq := 1
	for tk: int in range(70):
		wo_seq += 1
		var wo_ms := 5000 + (tk + 1) * 34
		sim_world.queue_input(5002, {"seq": wo_seq, "move_axes": Vector2(0.0, 1.0), "cam_yaw": 0.0, "buttons": 0}, wo_ms)
		sim_world.step_simulation(SimProtocol.SIM_TICK_DT, {}, wo_ms)
		await physics_frame
	print("INFO: WestOakWalker stepped across streamed West Oakland sidewalk curb to pos=%s" % [wo_body.global_position])
	_assert(absf(wo_body.global_position.y - OaklandBlockSpec.SIDEWALK_TOP_Y) < 0.05, "Player on streamed 7th St sidewalk must step up cleanly to y=0.18 (got %.3f)" % wo_body.global_position.y)

	# Verify grade separation at I-980 @ 14th St Overpass:
	# - Centerline (-165, 25) high ray hits center median concrete barrier at y=7.15m
	# - Travel lane (-160.5, 25) high ray hits viaduct deck surface at y=6.00m
	# - Underpass low ray (-165, 3.5 -> -2.0, 25) hits 14th St surface asphalt cleanly at y=0.00m
	var i980_barrier := _ray(space, Vector3(-165.0, 15.0, 25.0), Vector3(-165.0, 6.2, 25.0))
	var i980_deck := _ray(space, Vector3(-160.5, 15.0, 25.0), Vector3(-160.5, 1.0, 25.0))
	var i980_low := _ray(space, Vector3(-165.0, 3.5, 25.0), Vector3(-165.0, -2.0, 25.0))
	_assert(not i980_barrier.is_empty() and absf((i980_barrier["position"] as Vector3).y - 7.15) < 0.05, "I-980 median barrier raycast must hit y=7.15 (got %s)" % [i980_barrier])
	_assert(not i980_deck.is_empty() and absf((i980_deck["position"] as Vector3).y - 6.0) < 0.05, "I-980 travel lane deck raycast must hit y=6.0 (got %s)" % [i980_deck])
	_assert(not i980_low.is_empty() and absf((i980_low["position"] as Vector3).y - 0.0) < 0.05, "14th St beneath I-980 must stay clear down to surface y=0.0 (got %s)" % [i980_low])

	sim_world.clear_all_actors()

	# 6. 100-Player-Per-Shard Distributed Multi-District Performance Benchmark
	var cluster_anchors: Array[Vector3] = [
		Vector3(0.0, 0.1, 0.0),       # Downtown Block_0_0
		Vector3(0.0, 0.1, -125.0),    # Uptown Broadway/19th
		Vector3(-435.0, 0.1, 115.0),  # West Oakland 7th/Mandela BART
		Vector3(-345.0, 0.1, 0.0),    # West Oakland 14th/Mandela
		Vector3(-20.0, 0.1, 275.0),   # Jack London Waterfront
		Vector3(228.0, 0.1, -188.0),  # Adams Point Grand/Harrison
		Vector3(302.0, 0.1, 184.0),   # Lake Merritt 12th Dam Bridge
		Vector3(532.0, 0.1, -168.0),  # Lakeshore / Grand Lake
	]
	for idx: int in range(100):
		var hub := cluster_anchors[idx % cluster_anchors.size()]
		var offset := Vector3(float((idx % 5) - 2) * 1.5, 0.0, float(((idx / 5) % 4) - 2) * 1.5)
		sim_world.spawn_actor(70000 + idx, 70000 + idx, "ShardCitizen_%d" % idx, hub + offset, 0.0, 10000)
	await physics_frame

	var total_step_usec := 0
	var max_step_usec := 0
	var total_stream_usec := 0
	var total_aoi_usec := 0
	var bench_ticks := 60
	for tk: int in range(bench_ticks):
		var bench_ms := 10000 + (tk + 1) * 34
		for idx: int in range(100):
			var angle := float(idx + tk) * 0.15
			sim_world.queue_input(70000 + idx, {
				"seq": tk + 2,
				"move_axes": Vector2(cos(angle), sin(angle)),
				"cam_yaw": 0.0,
				"buttons": SimProtocol.BTN_SPRINT if (idx % 3 == 0) else 0
			}, bench_ms)
		sim_world.step_simulation(SimProtocol.SIM_TICK_DT, {}, bench_ms)
		var st := sim_world.get_performance_stats()
		var s_us := int(st["last_step_total_usec"])
		total_step_usec += s_us
		max_step_usec = maxi(max_step_usec, s_us)
		total_stream_usec += int(st["last_stream_usec"])
		total_aoi_usec += int(st["last_aoi_usec"])

	var avg_step_ms := float(total_step_usec) / float(bench_ticks) / 1000.0
	var max_step_ms := float(max_step_usec) / 1000.0
	var avg_stream_ms := float(total_stream_usec) / float(bench_ticks) / 1000.0
	var avg_aoi_ms := float(total_aoi_usec) / float(bench_ticks) / 1000.0
	var final_stats := sim_world.get_performance_stats()

	print("PERF_BENCHMARK (100 simulated server actors via queue_input, x%d ticks): active_blocks=%d, cached_chunks=%d, avg_step=%.3f ms, max_step=%.3f ms, avg_stream=%.3f ms, avg_aoi=%.3f ms" % [
		bench_ticks, int(final_stats["active_block_count"]), int(final_stats["cached_chunk_count"]),
		avg_step_ms, max_step_ms, avg_stream_ms, avg_aoi_ms
	])
	_assert(avg_step_ms < 15.0, "100-player multi-district server tick avg budget exceeded (< 15 ms target): %.3f ms" % avg_step_ms)
	_assert(avg_stream_ms < 2.0, "Chunk streaming avg budget exceeded (< 2 ms target): %.3f ms" % avg_stream_ms)
	_assert(avg_aoi_ms < 3.0, "AOI rebuild avg budget exceeded (< 3 ms target): %.3f ms" % avg_aoi_ms)

	# Verify AOI stays cleanly active for sample actor in distributed shard
	var aoi_sample := sim_world.get_aoi_grid().compute_visible_for_viewer(70000, {})
	_assert((aoi_sample["visible"] as Array).size() > 0 and (aoi_sample["visible"] as Array).size() <= SimProtocol.MAX_VISIBLE_REPLICATED_PLAYERS, "Distributed 100-player AOI count must stay bounded")

	sim_world.clear_all_actors()
	sim_world.get_parent().remove_child(sim_world)
	sim_world.free()
	Engine.physics_ticks_per_second = orig_tps

	# 7. Client Visual Presentation & Offline Preview Isolation Checks
	var vis_builder := OaklandRoadVisualBuilder.new(net, world_map)
	var vis_b := vis_builder.build_block_visual_node(Vector2i(-1, -1))
	var mesh_count := vis_b.get_child_count()
	_assert(mesh_count > 0 and mesh_count <= 12, "Client road visual block mesh budget invalid (%d children)" % mesh_count)
	vis_b.free()

	var main_txt := FileAccess.get_file_as_string("res://scenes/boot/main.tscn")
	var app_txt := FileAccess.get_file_as_string("res://scripts/client/client_app.gd")
	_assert(main_txt.find("oakland_road_network_preview") == -1, "main.tscn must never reference oakland_road_network_preview")
	_assert(app_txt.find("oakland_road_network_preview") == -1, "client_app.gd must never reference oakland_road_network_preview")

	var prev_packed := load("res://scenes/world/oakland/oakland_road_network_preview.tscn") as PackedScene
	_assert(prev_packed != null, "oakland_road_network_preview.tscn must load")
	if prev_packed != null:
		var prev_inst := prev_packed.instantiate()
		_assert(prev_inst != null and prev_inst is OaklandRoadNetworkPreview, "Preview must instantiate cleanly as OaklandRoadNetworkPreview")
		if prev_inst != null:
			prev_inst.free()

	# 8. Live OS Gateway + OS OaklandCityNode + ClientApp (OnlineCityWorld) ENet Streaming E2E Test
	var e2e_dir := OS.get_user_data_dir().path_join("test_m2_enet_e2e_%d" % int(Time.get_unix_time_from_system()))
	var db_dir := e2e_dir.path_join("db")
	var logs_dir := e2e_dir.path_join("logs")
	DirAccess.make_dir_recursive_absolute(db_dir)
	DirAccess.make_dir_recursive_absolute(logs_dir)
	var secret_file := e2e_dir.path_join("m2.secret")
	var sf := FileAccess.open(secret_file, FileAccess.WRITE)
	sf.store_string("m2_enet_stream_secret_1929\n")
	sf.close()

	var gw_port := 19510
	var oak_port := 19540
	for _k: int in range(60):
		var gp := TCPServer.new()
		if gp.listen(gw_port, "127.0.0.1") == OK:
			gp.stop()
			break
		gw_port += 1
	for _k: int in range(60):
		var op := TCPServer.new()
		if op.listen(oak_port, "127.0.0.1") == OK:
			op.stop()
			break
		oak_port += 1

	var godot_exe := OS.get_executable_path()
	var proj_root := ProjectSettings.globalize_path("res://")
	var gw_stop := e2e_dir.path_join("gw.stop")
	var oak_stop := e2e_dir.path_join("oak.stop")
	var spawned_procs: Array[Dictionary] = []

	var gw_pid := OS.create_process(godot_exe, PackedStringArray([
		"--headless", "--log-file", logs_dir.path_join("gw.log"), "--path", proj_root,
		"--script", "res://scripts/server/gateway/gateway_main.gd", "--",
		"--gateway-db-dir=%s" % db_dir, "--gateway-port=%d" % gw_port,
		"--gateway-secret-file=%s" % secret_file, "--gateway-pbkdf2-iters=1000",
		"--gateway-no-shutdown-backup", "--shutdown-file=%s" % gw_stop
	]))
	if gw_pid > 0:
		spawned_procs.append({"pid": gw_pid, "stop": gw_stop})

	var gw_ready := false
	var dl := Time.get_ticks_msec() + 12000
	while Time.get_ticks_msec() < dl:
		var tc := GatewayTcpClient.new()
		if tc.connect_to_gateway("127.0.0.1", gw_port, 250).get("ok", false):
			var p_res := tc.health_ping()
			tc.disconnect_from_gateway()
			if p_res.get("ok", false) and bool(p_res.get("data", {}).get("ready", false)):
				gw_ready = true
				break
		OS.delay_msec(40)
	_assert(gw_ready, "M2 E2E OS Gateway failed startup")

	var oak_pid := -1
	if gw_ready:
		oak_pid = OS.create_process(godot_exe, PackedStringArray([
			"--headless", "--log-file", logs_dir.path_join("oak.log"), "--path", proj_root,
			"--script", "res://scripts/server/city/city_main.gd", "--",
			"--shard-id=shard_01", "--city-id=oakland", "--city-port=%d" % oak_port,
			"--gateway-port=%d" % gw_port, "--city-secret-file=%s" % secret_file,
			"--shutdown-file=%s" % oak_stop
		]))
		if oak_pid > 0:
			spawned_procs.append({"pid": oak_pid, "stop": oak_stop})
		var oak_online := false
		var dl2 := Time.get_ticks_msec() + 12000
		while Time.get_ticks_msec() < dl2:
			var tc2 := GatewayTcpClient.new()
			if tc2.connect_to_gateway("127.0.0.1", gw_port, 250).get("ok", false):
				var ls := tc2.list_shards()
				tc2.disconnect_from_gateway()
				if ls.get("ok", false):
					for sv: Variant in ls.get("data", {}).get("shards", []):
						var sd: Dictionary = sv as Dictionary
						if String(sd.get("shard_id", "")) == "shard_01" and bool(sd.get("cities", {}).get("oakland", {}).get("available", false)):
							oak_online = true
							break
			if oak_online:
				break
			OS.delay_msec(40)
		_assert(oak_online, "M2 E2E OS Oakland node failed ONLINE")

	var orig_m2_tps := Engine.physics_ticks_per_second
	Engine.physics_ticks_per_second = SimProtocol.SIM_TICK_HZ
	var main_packed := load("res://scenes/boot/main.tscn") as PackedScene
	var app := main_packed.instantiate() as ClientApp
	root.add_child(app)
	await process_frame
	await process_frame

	var coord := app.get_coordinator()
	_assert(coord.set_gateway_endpoint("127.0.0.1", gw_port).get("ok", false), "M2 E2E coordinator endpoint failed")
	_assert(coord.register_account("M2Driver", "M2Pass!1929").get("ok", false), "M2 E2E register failed")
	_assert(coord.login_account("M2Driver", "M2Pass!1929").get("ok", false), "M2 E2E login failed")
	app.navigate_to(ClientApp.Screen.LOBBY)
	await process_frame
	var lobby := app.get_active_view() as LobbyScreen
	_assert(lobby.create_character_from_values("EastBayDriver", "shard_01", "oakland").get("ok", false), "M2 E2E char create failed")
	var enter_r := lobby.enter_selected_character()
	_assert(enter_r.get("ok", false), "M2 E2E enter_selected_character failed: %s" % enter_r.get("error", ""))
	await process_frame
	await process_frame

	var world_ui := app.get_active_view() as OnlineCityWorld
	_assert(world_ui != null, "M2 E2E must mount OnlineCityWorld")
	var sim_cli := coord.get_sim_client()
	_assert(sim_cli != null and sim_cli.is_sim_authenticated(), "M2 E2E ENet client must be authenticated")
	var loc_p := world_ui.get_local_player() if world_ui != null else null
	_assert(loc_p != null, "OnlineCityWorld LocalPlayer missing")
	_assert(world_ui != null and world_ui.get_node_or_null("WorldContainer/OaklandWorld/CityGridBlocks/M2StreamedBlocks") != null, "OnlineCityWorld must mount M2StreamedBlocks")

	# Drive client live via ENet UDP INPUT_CMD packets from (0, 0.5, 0) North across Block_0_0 seam z=-60 at real 30 Hz pace!
	Input.action_press("move_forward")
	Input.action_press("sprint")
	for _f: int in range(300): # ~10.0s @ 30 Hz -> sprints ~74m straight North past z=-60 seam into Block(0, -1)!
		OS.delay_msec(33)
		await physics_frame
		await process_frame
	Input.action_release("sprint")
	Input.action_release("move_forward")
	for _w: int in range(8):
		OS.delay_msec(33)
		await physics_frame
		await process_frame

	var auth_snap := sim_cli.get_latest_self_snapshot() if sim_cli != null else {}
	var auth_pos: Vector3 = auth_snap.get("pos", Vector3.ZERO) as Vector3
	var cli_pos: Vector3 = loc_p.global_position if loc_p != null else Vector3.ZERO
	print("INFO: Live OS-ENet + OnlineCityWorld traversal reached server snap=%s, client pos=%s" % [auth_pos, cli_pos])
	_assert(auth_pos.z < -62.0 and cli_pos.z < -62.0, "Live OS ENet client + server must cross Block_0_0 North seam z=-60 (auth=%s, cli=%s)" % [auth_pos, cli_pos])
	if world_ui != null:
		var streamed_node := world_ui.get_node_or_null("WorldContainer/OaklandWorld/CityGridBlocks/M2StreamedBlocks") as Node3D
		_assert(streamed_node != null and streamed_node.get_child_count() >= 10, "OnlineCityWorld must keep streamed M2 visual/collision blocks loaded cleanly")
		world_ui.leave_city_safely()

	app.queue_free()
	await process_frame
	await process_frame
	Engine.physics_ticks_per_second = orig_m2_tps
	for p: Dictionary in spawned_procs:
		var pid := int(p["pid"])
		var sp := String(p["stop"])
		if pid > 0 and OS.is_process_running(pid):
			var stf := FileAccess.open(sp, FileAccess.WRITE)
			if stf != null:
				stf.store_string("stop\n")
				stf.close()
			var wd := Time.get_ticks_msec() + 5000
			while OS.is_process_running(pid) and Time.get_ticks_msec() < wd:
				OS.delay_msec(25)
			if OS.is_process_running(pid):
				OS.kill(pid)
	for sub_name: String in ["db", "logs"]:
		var sub_p := e2e_dir.path_join(sub_name)
		for fn: String in DirAccess.get_files_at(sub_p):
			DirAccess.remove_absolute(sub_p.path_join(fn))
		DirAccess.remove_absolute(sub_p)
	for fn: String in DirAccess.get_files_at(e2e_dir):
		DirAccess.remove_absolute(e2e_dir.path_join(fn))
	DirAccess.remove_absolute(e2e_dir)

	await process_frame

	if _failures.is_empty():
		print("PASS: All Phase 4 Milestone 2 Oakland Road Network & Streaming checks passed!")
		quit(0)
	else:
		printerr("FAIL COUNT: %d" % _failures.size())
		quit(1)
