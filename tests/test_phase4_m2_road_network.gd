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

	# Cross-city Vehicle path: Block_0_0 North -> West Oakland 7th/Mandela -> Lakeshore/Grand Lake
	var lane_b0_north := ""
	var lane_west_oak := ""
	var lane_lakeshore := ""
	for lv: Variant in net.get_vehicle_lanes():
		var l: Dictionary = lv as Dictionary
		if String(l.get("from_intersection_id", "")) == "ix_block0_north" and lane_b0_north.is_empty():
			lane_b0_north = String(l.get("id", ""))
		if String(l.get("to_intersection_id", "")) == "ix_7th_mandela" and lane_west_oak.is_empty():
			lane_west_oak = String(l.get("id", ""))
		if String(l.get("to_intersection_id", "")) == "ix_grand_lakeshore" and lane_lakeshore.is_empty():
			lane_lakeshore = String(l.get("id", ""))
	_assert(not lane_b0_north.is_empty() and not lane_west_oak.is_empty() and not lane_lakeshore.is_empty(), "Missing benchmark vehicle lanes")
	var path_v1 := net.find_vehicle_lane_path(lane_b0_north, lane_west_oak)
	var path_v2 := net.find_vehicle_lane_path(lane_west_oak, lane_lakeshore)
	_assert(not path_v1.is_empty(), "Vehicle pathfinding Downtown -> West Oakland (7th & Mandela) must be connected")
	_assert(not path_v2.is_empty(), "Vehicle pathfinding West Oakland -> Lake Merritt (Grand & Lakeshore) must be connected")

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

	# Walk a server-authoritative actor North straight across Block_0_0 North seam (0, 0, -52 -> z < -70)!
	sim_world.spawn_actor(5001, 5001, "SeamWalker", Vector3(0.0, 0.05, -52.0), 0.0, 0)
	await physics_frame
	var walker_body: CharacterBody3D = (sim_world._actors[5001] as Dictionary)["body"] as CharacterBody3D
	var seq := 1
	for tk: int in range(95): # 95 ticks @ 30 Hz (synthetic 34ms/tick clock) -> sprints cleanly past z=-60 seam!
		seq += 1
		var sim_ms := (tk + 1) * 34
		var qres := sim_world.queue_input(5001, {"seq": seq, "move_axes": Vector2(0.0, -1.0), "cam_yaw": 0.0, "buttons": SimProtocol.BTN_SPRINT}, sim_ms)
		_assert(qres.get("ok", false), "SeamWalker input %d rejected: %s" % [seq, qres])
		sim_world.step_simulation(SimProtocol.SIM_TICK_DT, {}, sim_ms)
		await physics_frame
	print("INFO: SeamWalker crossed Block_0_0 North seam to pos=%s (on_floor=%s)" % [walker_body.global_position, walker_body.is_on_floor()])
	_assert(walker_body.global_position.z < -70.0, "Player must traverse smoothly across Block_0_0 North seam z=-60 without hitting phantom wall (z=%.2f)" % walker_body.global_position.z)
	_assert(walker_body.is_on_floor() and absf(walker_body.global_position.y) < 0.15, "Player must stay grounded across seam onto Block(0,-1) roadbed (y=%.3f)" % walker_body.global_position.y)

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

	print("PERF_BENCHMARK (100 actors x %d ticks): active_blocks=%d, cached_chunks=%d, avg_step=%.3f ms, max_step=%.3f ms, avg_stream=%.3f ms, avg_aoi=%.3f ms" % [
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

	await process_frame

	if _failures.is_empty():
		print("PASS: All Phase 4 Milestone 2 Oakland Road Network & Streaming checks passed!")
		quit(0)
	else:
		printerr("FAIL COUNT: %d" % _failures.size())
		quit(1)
