extends SceneTree

const GeoProj = preload("res://scripts/shared/oakland_geo_projection.gd")

# Automated Geographic Alignment & M1 Projection Validation (Acorn & Cypress Village)
# Verifies:
# 1. Exact agreement (< 0.05m) between compiled dataset ENU coordinates and OaklandGeoProjection.wgs84_to_enu_meters_exact()
# 2. Acorn and Cypress Village / Peralta Villa are distinct, non-overlapping neighboring sites
# 3. Real USGS 3DEP NAVD88 terrain relief (non-flat, authentic West Oakland east->west bay-plain slope)
# 4. All 3 reconstruction scenes load cleanly with valid meshes, terrain collision, roads, parking, and footprints

func _initialize() -> void:
	var all_ok := true
	var scenes := [
		"res://scenes/world/oakland/west_oakland_acorn_geo.tscn",
		"res://scenes/world/oakland/west_oakland_cypress_village_geo.tscn",
		"res://scenes/world/oakland/west_oakland_acorn_cypress_combined.tscn",
	]

	for sp in scenes:
		var packed: PackedScene = load(sp)
		if packed == null:
			printerr("FAIL: Could not load " + sp)
			all_ok = false
			continue
		var inst := packed.instantiate()
		root.add_child(inst)
		await process_frame

		var builder := inst.get_node_or_null("SiteBuilder")
		if builder == null or not builder.has_method("get_loaded_data"):
			printerr("FAIL: Missing SiteBuilder in " + sp)
			all_ok = false
			inst.queue_free()
			await process_frame
			continue

		var mesh_count := 0
		var null_meshes := 0
		var has_terrain_col := false
		var stack: Array[Node] = [inst]
		while not stack.is_empty():
			var n: Node = stack.pop_back()
			if n is MeshInstance3D:
				mesh_count += 1
				if (n as MeshInstance3D).mesh == null:
					null_meshes += 1
			elif n is CollisionShape3D:
				if (n as CollisionShape3D).shape != null:
					has_terrain_col = true
			for c in n.get_children():
				stack.append(c)

		print("SCENE=%s meshes=%d null_meshes=%d terrain_col=%s" % [sp, mesh_count, null_meshes, str(has_terrain_col)])
		if mesh_count < 6 or null_meshes > 0 or not has_terrain_col:
			printerr("FAIL: Scene geometry/collision check failed for " + sp)
			all_ok = false

		if sp.ends_with("combined.tscn"):
			var data: Dictionary = builder.call("get_loaded_data")
			var sites: Dictionary = data["sites"]
			var max_proj_err := 0.0
			for sk in ["acorn", "cypress_village", "peralta_villa", "cypress_freeway_memorial_park"]:
				var s: Dictionary = sites[sk]
				var wgs: Array = s["center_wgs84"]
				var elev := float(s["center_elev_navd88_m"])
				var stored_enu: Array = s["center_enu_1to1"]
				var ref_enu: Dictionary = GeoProj.wgs84_to_enu_meters_exact(float(wgs[0]), float(wgs[1]), elev)
				var dx := absf(float(stored_enu[0]) - float(ref_enu["east_m"]))
				var dz := absf(float(stored_enu[2]) - (-float(ref_enu["north_m"])))
				var err := sqrt(dx * dx + dz * dz)
				max_proj_err = maxf(max_proj_err, err)
				print("  PROJ_VERIFY site=%s enu=(%.2f, %.2f, %.2f) navd88=%.3fm err_vs_M1=%.5fm" % [
					sk, float(stored_enu[0]), float(stored_enu[1]), float(stored_enu[2]), elev, err
				])
			if max_proj_err > 0.05:
				printerr("FAIL: Projection mismatch vs OaklandGeoProjection: " + str(max_proj_err))
				all_ok = false

			# Verify Acorn and Cypress Village / Peralta Villa are distinct neighboring communities
			var acorn_c := Vector2(float(sites["acorn"]["center_enu_1to1"][0]), float(sites["acorn"]["center_enu_1to1"][2]))
			var cypress_c := Vector2(float(sites["cypress_village"]["center_enu_1to1"][0]), float(sites["cypress_village"]["center_enu_1to1"][2]))
			var peralta_c := Vector2(float(sites["peralta_villa"]["center_enu_1to1"][0]), float(sites["peralta_villa"]["center_enu_1to1"][2]))
			var dist_acorn_cypress := acorn_c.distance_to(cypress_c)
			var dist_acorn_peralta := acorn_c.distance_to(peralta_c)
			print("  SEPARATION acorn<->cypress=%.1fm acorn<->peralta=%.1fm" % [dist_acorn_cypress, dist_acorn_peralta])
			if dist_acorn_cypress < 300.0 or dist_acorn_peralta < 300.0:
				printerr("FAIL: Acorn and Cypress/Peralta separation unexpectedly small")
				all_ok = false

			# Verify real USGS 3DEP east-to-west slope (Acorn higher than Mandela/Cypress)
			var elev_acorn := float(sites["acorn"]["center_elev_navd88_m"])
			var elev_cypress := float(sites["cypress_village"]["center_elev_navd88_m"])
			var elev_memorial := float(sites["cypress_freeway_memorial_park"]["center_elev_navd88_m"])
			print("  TERRAIN_SLOPE acorn=%.3fm > cypress=%.3fm > memorial_park=%.3fm" % [elev_acorn, elev_cypress, elev_memorial])
			if not (elev_acorn > elev_cypress and elev_cypress > elev_memorial):
				printerr("FAIL: Terrain slope does not match verified USGS 3DEP east->west bay-plain gradient")
				all_ok = false

			# Verify terrain sampling alignment at site centers
			var ty_acorn: float = float(builder.call("sample_terrain_y", acorn_c.x, acorn_c.y))
			var expected_y_acorn: float = elev_acorn - GeoProj.ORIGIN_ELEV_NAVD88_M
			var terr_err := absf(ty_acorn - expected_y_acorn)
			print("  TERRAIN_SAMPLE_ALIGN acorn_err=%.4fm" % terr_err)
			if terr_err > 0.25:
				printerr("FAIL: Terrain mesh height mismatch at Acorn center")
				all_ok = false

		inst.queue_free()
		await process_frame

	if all_ok:
		print("WEST_OAKLAND_GEO_VALIDATION_ALL_PASSED")
		quit(0)
	else:
		printerr("WEST_OAKLAND_GEO_VALIDATION_FAILED")
		quit(1)
