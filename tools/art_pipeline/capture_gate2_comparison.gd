extends SceneTree
## Gate 2 Identical-Camera Style Comparison Capture (Direction D vs. Refined Graphic Novel)
## Captures identical locked cameras across Daytime, Golden Hour, and Rainy Night
## PLUS verifies the new baked arms-down rest pose, AnimationTree (Idle/Walk/Run), and TwoBoneIK3D nodes!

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

	var py := world.sample_terrain_y(-1425.2, -31.5)
	var cams := {
		"tps": [Vector3(-1426.0, py + 1.82, -27.4), Vector3(-1422.5, py + 1.45, -46.0)],
		"storefront": [Vector3(-1423.2, py + 2.0, -39.5), Vector3(-1418.0, py + 2.4, -52.0)],
		"char_front": [Vector3(-1423.8, py + 1.38, -33.2), Vector3(-1425.2, py + 1.15, -31.5)],
	}

	var captured := []
	# 1. Identical-camera comparison: Direction D vs Refined Graphic Novel across all 3 lighting modes
	for style in ["direction_d", "graphic_novel_refined"]:
		world.set_art_style(style)
		for mode in ["golden_hour", "daytime", "rainy_night"]:
			world.set_lighting_mode(mode)
			for _w in range(6):
				await process_frame
			var cs: Array = cams["tps"]
			cam.global_position = cs[0]
			cam.look_at(cs[1], Vector3.UP)
			await process_frame
			await process_frame
			var fn := "gate2_%s_%s_tps.png" % [style, mode]
			root.get_texture().get_image().save_png(OUT_DIR + "/" + fn)
			captured.append(fn)

		# Storefront close-up in Golden Hour for both styles
		world.set_lighting_mode("golden_hour")
		for _w in range(4):
			await process_frame
		var sf: Array = cams["storefront"]
		cam.global_position = sf[0]
		cam.look_at(sf[1], Vector3.UP)
		await process_frame
		await process_frame
		var sfn := "gate2_%s_golden_hour_storefront.png" % style
		root.get_texture().get_image().save_png(OUT_DIR + "/" + sfn)
		captured.append(sfn)

	# 2. Front-lit character close-up verifying permanent arms-down rest pose (Idle) & Run locomotion!
	world.set_art_style("direction_d")
	world.set_lighting_mode("daytime")
	for _w in range(6):
		await process_frame
	var cf: Array = cams["char_front"]
	cam.global_position = cf[0]
	cam.look_at(cf[1], Vector3.UP)
	await process_frame
	await process_frame
	root.get_texture().get_image().save_png(OUT_DIR + "/gate2_char_arms_down_idle.png")
	captured.append("gate2_char_arms_down_idle.png")

	world.set_character_demo_motion(true, "Run")
	for _w in range(14):
		await process_frame
	var ppos := world.player_node.global_position
	cam.global_position = ppos + Vector3(2.2, 1.38, -2.2)
	cam.look_at(ppos + Vector3(0.0, 1.12, 0.0), Vector3.UP)
	await process_frame
	await process_frame
	root.get_texture().get_image().save_png(OUT_DIR + "/gate2_char_run_locomotion.png")
	captured.append("gate2_char_run_locomotion.png")

	var summary := {
		"acorn_footprints_verified": world.acorn_footprint_count,
		"animation_tree_active": world._player_anim_tree != null and world._player_anim_tree.active,
		"two_bone_ik_nodes": world._player_ik_nodes.size(),
		"captured_count": captured.size(),
		"captured_files": captured,
	}
	print("GATE2_CAPTURE_OK:", JSON.stringify(summary))
	quit(0)
