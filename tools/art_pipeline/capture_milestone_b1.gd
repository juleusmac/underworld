extends SceneTree
## Milestone B-1 Visual Verification Capture:
## Captures the new 3-story reusable modular West Oakland commercial building (Golden Hour & Rainy Night)
## AND the proximity-streamed enterable Adeline Corner Market interior!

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

	var mod_root := world.get_node_or_null("MilestoneB1_ModularCommercialAnchor") as Node3D
	var base_pos := mod_root.global_position if mod_root != null else Vector3(-1436.2, -5.8, -37.5)
	# Front of the Blender asset is -Z in Godot local space
	var front := -mod_root.global_transform.basis.z if mod_root != null else Vector3(1, 0, 0)
	var right := mod_root.global_transform.basis.x if mod_root != null else Vector3(0, 0, 1)

	# 1. Exterior 3-story modular commercial building (FRONT!) — Golden Hour
	world.set_lighting_mode("golden_hour")
	for _w in range(6):
		await process_frame
	cam.global_position = base_pos + front * 13.0 + right * 3.0 + Vector3(0.0, 4.2, 0.0)
	cam.look_at(base_pos + Vector3(0.0, 4.8, 0.0), Vector3.UP)
	await process_frame
	await process_frame
	root.get_texture().get_image().save_png(OUT_DIR + "/b1_modular_building_exterior_golden_hour.png")

	# 2. Exterior 3-story modular commercial building (FRONT!) — Rainy Night
	world.set_lighting_mode("rainy_night")
	for _w in range(6):
		await process_frame
	root.get_texture().get_image().save_png(OUT_DIR + "/b1_modular_building_exterior_rainy_night.png")

	# 3. Enterable Adeline Corner Market Interior (standing inside entry looking across checkout & aisles!)
	world.set_lighting_mode("golden_hour")
	var int_root := mod_root.get_node_or_null("Mod_EnterableMarketInterior") as Node3D if mod_root != null else null
	if int_root != null:
		int_root.visible = true
		var ipos := int_root.global_position
		cam.global_position = ipos + front * 2.3 + right * 1.4 + Vector3(0.0, 1.75, 0.0)
		cam.look_at(ipos - front * 2.2 - right * 0.8 + Vector3(0.0, 1.15, 0.0), Vector3.UP)
		for _w in range(6):
			await process_frame
		root.get_texture().get_image().save_png(OUT_DIR + "/b1_enterable_market_interior.png")

	print("B1_CAPTURE_OK:", JSON.stringify({
		"acorn_footprints_verified": world.acorn_footprint_count,
		"modular_anchor_present": mod_root != null,
		"interior_present": int_root != null,
	}))
	quit(0)
