extends SceneTree

# Automated Godot 4.7.2 Compatibility GLB Import, Rig/Animation, Vehicle Pivot,
# Sky3D, and Terrain3D Verification Test.

const GLBS := [
	"res://assets/models/glb/vehicles/oakland_coupe_v2.glb",
	"res://assets/models/glb/characters/oakland_player_rigged_v2.glb",
	"res://assets/models/glb/architecture/oakland_window_bay_v2.glb",
	"res://assets/models/glb/architecture/oakland_balcony_unit_v2.glb",
	"res://assets/models/glb/architecture/oakland_rooftop_hvac_v2.glb",
	"res://assets/models/glb/foliage/oakland_palm_hero_v2.glb",
	"res://assets/models/glb/foliage/oakland_street_tree_v2.glb",
	"res://assets/models/glb/props/ph_street_lamp_opt.glb",
	"res://assets/models/glb/props/ph_fire_hydrant_opt.glb",
	"res://assets/models/glb/props/ph_metal_trash_can_opt.glb",
	"res://assets/models/glb/props/ph_street_bench_opt.glb",
	"res://assets/models/glb/props/ph_utility_box_opt.glb",
	"res://assets/models/glb/props/ph_aircon_unit_opt.glb",
	"res://assets/models/glb/props/ph_shrub_opt.glb",
]

func _initialize() -> void:
	var failures := 0
	var summary: Array[Dictionary] = []

	for path in GLBS:
		var ps: PackedScene = load(path)
		if ps == null:
			printerr("IMPORT_FAIL: " + path)
			failures += 1
			continue
		var inst := ps.instantiate()
		var meshes := 0
		var skels := 0
		var bones := 0
		var anims: PackedStringArray = []
		var node_names: Array[String] = []
		var stack: Array[Node] = [inst]
		while not stack.is_empty():
			var n: Node = stack.pop_back()
			node_names.append(n.name)
			if n is MeshInstance3D:
				meshes += 1
			elif n is Skeleton3D:
				skels += 1
				bones += (n as Skeleton3D).get_bone_count()
			elif n is AnimationPlayer:
				anims = (n as AnimationPlayer).get_animation_list()
			for c in n.get_children():
				stack.append(c)

		var rec := {
			"path": path,
			"meshes": meshes,
			"skeletons": skels,
			"bones": bones,
			"animations": Array(anims),
		}
		if path.ends_with("oakland_coupe_v2.glb"):
			var wheels_ok := true
			for w in ["Wheel_FL", "Wheel_FR", "Wheel_RL", "Wheel_RR"]:
				if not node_names.has(w):
					wheels_ok = false
			rec["wheels_4_pivots_ok"] = wheels_ok
			if not wheels_ok:
				failures += 1
		if path.ends_with("oakland_player_rigged_v2.glb"):
			var rig_ok := (skels >= 1 and bones >= 19 and anims.size() >= 1)
			rec["rig_and_anim_ok"] = rig_ok
			if not rig_ok:
				failures += 1

		summary.append(rec)
		print("GODOT_GLB_OK " + JSON.stringify(rec))
		inst.free()

	var sky3d_ok := ResourceLoader.exists("res://addons/sky_3d/src/Sky3D.gd")
	var terrain3d_ok := ClassDB.class_exists(&"Terrain3D")
	print("ADDONS_CHECK sky3d_script=%s terrain3d_gdext=%s" % [str(sky3d_ok), str(terrain3d_ok)])

	var f := FileAccess.open("res://docs/art_pipeline/godot_import_verification.json", FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify({
			"godot_version": Engine.get_version_info().get("string", ""),
			"renderer": ProjectSettings.get_setting("rendering/renderer/rendering_method", ""),
			"sky3d_script_found": sky3d_ok,
			"terrain3d_gdextension_loaded": terrain3d_ok,
			"failures": failures,
			"assets": summary,
		}, "  "))
		f.close()

	print("GODOT_IMPORT_TEST_DONE failures=%d" % failures)
	quit(0 if failures == 0 else 1)
