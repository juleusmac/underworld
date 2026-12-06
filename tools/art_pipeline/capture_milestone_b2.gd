extends SceneTree
## Milestone B-2 Visual Verification Capture:
## Captures:
##   1. b2_craftsman_duplex_golden_hour.png & b2_craftsman_duplex_rainy_night.png
##   2. b2_commercial_row_market_barber_golden_hour.png & b2_commercial_row_rainy_night.png
##   3. b2_market_interior_v2_stocked.png (upgraded stocked shelves, drink coolers, checkout)

const OUT_DIR := "C:/Users/shatt/.gemini/antigravity/brain/492eac3d-837b-4afb-8da6-9bc9e4fcd091"

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	var scene_res: PackedScene = load("res://scenes/world/oakland/west_oakland_underworld_dir_d_poc.tscn")
	var world := scene_res.instantiate() as WestOaklandUnderworldDirDPOC
	root.add_child(world)
	await process_frame
	await process_frame

	var cam := Camera3D.new()
	cam.fov = 58.0
	cam.near = 0.1
	cam.far = 2200.0
	world.add_child(cam)
	cam.make_current()

	var market_root := world.get_node_or_null("MilestoneB1_ModularCommercialAnchor") as Node3D
	var barber_root := world.get_node_or_null("MilestoneB2_BarberCommercialRow") as Node3D
	var dup_root := world.get_node_or_null("MilestoneB2_CraftsmanDuplex") as Node3D

	var front := -market_root.global_transform.basis.z
	var right := market_root.global_transform.basis.x

	# 1. Commercial Row (Adeline Corner Market + 1929 Cuts & Fades Barbershop) — Golden Hour & Rainy Night
	var mid_row := 0.5 * (market_root.global_position + barber_root.global_position)
	world.set_lighting_mode("golden_hour")
	for _w in range(6):
		await process_frame
	cam.global_position = mid_row + front * 15.5 + right * 2.5 + Vector3(0.0, 3.8, 0.0)
	cam.look_at(mid_row + Vector3(0.0, 3.8, 0.0), Vector3.UP)
	await process_frame
	await process_frame
	root.get_texture().get_image().save_png(OUT_DIR + "/b2_commercial_row_golden_hour.png")

	world.set_lighting_mode("rainy_night")
	for _w in range(6):
		await process_frame
	root.get_texture().get_image().save_png(OUT_DIR + "/b2_commercial_row_rainy_night.png")

	# 2. West Oakland Craftsman Duplex — clean unobstructed front-3/4 portrait (Golden Hour & Rainy Night)
	if dup_root != null:
		var dp := dup_root.global_position
		world.set_lighting_mode("golden_hour")
		for _w in range(6):
			await process_frame
		cam.global_position = dp + front * 10.2 + right * 2.8 + Vector3(0.0, 3.2, 0.0)
		cam.look_at(dp + Vector3(0.0, 3.6, 0.0), Vector3.UP)
		await process_frame
		await process_frame
		root.get_texture().get_image().save_png(OUT_DIR + "/b2_craftsman_duplex_golden_hour.png")

		world.set_lighting_mode("rainy_night")
		for _w in range(6):
			await process_frame
		root.get_texture().get_image().save_png(OUT_DIR + "/b2_craftsman_duplex_rainy_night.png")

	# 3. Upgraded Adeline Corner Market v2 Interior (stocked shelves, drink coolers, checkout!)
	world.set_lighting_mode("golden_hour")
	var int_root := market_root.get_node_or_null("Mod_EnterableMarketInterior") as Node3D
	if int_root != null:
		int_root.visible = true
		var ipos := int_root.global_position
		cam.global_position = ipos + front * 2.4 + right * 0.8 + Vector3(0.0, 1.72, 0.0)
		cam.look_at(ipos - front * 2.4 - right * 0.6 + Vector3(0.0, 1.25, 0.0), Vector3.UP)
		for _w in range(6):
			await process_frame
		root.get_texture().get_image().save_png(OUT_DIR + "/b2_market_interior_v2_stocked.png")

	print("B2_CAPTURE_OK:", JSON.stringify({
		"acorn_footprints_verified": world.acorn_footprint_count,
		"craftsman_present": dup_root != null,
		"barber_present": barber_root != null,
		"market_v2_present": int_root != null,
	}))
	quit(0)
