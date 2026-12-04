extends SceneTree
## Deterministic scene & material builder for Phase 3 Milestone 2 (First 120m x 120m Oakland Block).
## Emits pure headless-safe oakland_block_collision.tscn, reusable modular props, oakland_block.tscn,
## oakland_world.tscn, and an OFFLINE-ONLY oakland_dev_preview.tscn cleanly under scenes/world/oakland/.

const ROOT_DIR := "res://scenes/world/oakland"
const MODULES_DIR := "res://scenes/world/oakland/modules"
const MATS_DIR := "res://assets/materials/oakland"

var _mats: Dictionary = {}


func _init() -> void:
	call_deferred("_build_all")


func _ensure_dirs() -> void:
	for rel: String in [ROOT_DIR, MODULES_DIR, MATS_DIR]:
		var abs_path := ProjectSettings.globalize_path(rel)
		DirAccess.make_dir_recursive_absolute(abs_path)


func _make_mat(
	key: String,
	albedo: Color,
	roughness: float = 0.85,
	metallic: float = 0.0,
	emission_color: Color = Color.BLACK,
	emission_energy: float = 0.0
) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = albedo
	m.roughness = roughness
	m.metallic = metallic
	if emission_energy > 0.0:
		m.emission_enabled = true
		m.emission = emission_color
		m.emission_energy_multiplier = emission_energy
	var path := "%s/%s.tres" % [MATS_DIR, key]
	ResourceSaver.save(m, path)
	var reloaded := load(path) as StandardMaterial3D
	_mats[key] = reloaded
	return reloaded


func _init_materials() -> void:
	# Official 1929 GAME ST. — THE UNDERWORLD grounded palette + brick/limestone urban accents
	_make_mat("asphalt", Color(0.085, 0.088, 0.098), 0.92, 0.0)
	_make_mat("alley_cobble", Color(0.145, 0.142, 0.138), 0.90, 0.0)
	_make_mat("concrete_sidewalk", Color(0.285, 0.295, 0.312), 0.88, 0.0)
	_make_mat("concrete_curb", Color(0.355, 0.365, 0.382), 0.82, 0.0)
	_make_mat("line_white", Color(0.92, 0.91, 0.87), 0.65, 0.0)
	_make_mat("line_gold", Color(0.84, 0.63, 0.18), 0.60, 0.0)
	_make_mat("brick_warm", Color(0.39, 0.19, 0.15), 0.88, 0.0)
	_make_mat("brick_dark", Color(0.25, 0.14, 0.12), 0.90, 0.0)
	_make_mat("limestone", Color(0.49, 0.47, 0.43), 0.84, 0.0)
	_make_mat("charcoal_facade", Color(0.11, 0.115, 0.13), 0.78, 0.08)
	_make_mat("slate_siding", Color(0.22, 0.25, 0.29), 0.84, 0.04)
	_make_mat("trim_black", Color(0.055, 0.058, 0.065), 0.55, 0.35)
	_make_mat("wood_door", Color(0.22, 0.14, 0.09), 0.74, 0.0)
	_make_mat("chrome", Color(0.76, 0.78, 0.80), 0.28, 0.82)
	_make_mat("glass_dark", Color(0.10, 0.13, 0.16), 0.20, 0.25)
	_make_mat("window_warm", Color(0.94, 0.72, 0.32), 0.25, 0.05, Color(0.95, 0.72, 0.28), 1.35)
	_make_mat("lamp_bulb", Color(1.0, 0.86, 0.54), 0.20, 0.0, Color(0.96, 0.76, 0.34), 2.4)
	_make_mat("gold_accent", Color(0.88, 0.66, 0.18), 0.42, 0.55, Color(0.88, 0.66, 0.18), 0.35)
	_make_mat("awning_burgundy", Color(0.38, 0.09, 0.11), 0.82, 0.0)
	_make_mat("awning_forest", Color(0.10, 0.25, 0.18), 0.82, 0.0)
	_make_mat("hydrant_red", Color(0.64, 0.12, 0.10), 0.52, 0.22)
	_make_mat("car_navy", Color(0.11, 0.16, 0.24), 0.42, 0.35)
	_make_mat("car_maroon", Color(0.32, 0.09, 0.11), 0.42, 0.35)
	_make_mat("car_olive", Color(0.17, 0.21, 0.15), 0.46, 0.28)
	_make_mat("car_black", Color(0.06, 0.06, 0.07), 0.38, 0.40)


func _mat(key: String) -> StandardMaterial3D:
	return _mats[key] as StandardMaterial3D


func _set_owner_recursive(node: Node, scene_root: Node) -> void:
	for child: Node in node.get_children():
		child.owner = scene_root
		if child.scene_file_path.is_empty():
			_set_owner_recursive(child, scene_root)


func _save_scene(root: Node, path: String) -> void:
	_set_owner_recursive(root, root)
	var packed := PackedScene.new()
	var err := packed.pack(root)
	if err != OK:
		printerr("Failed packing scene %s (err=%d)" % [path, err])
	else:
		ResourceSaver.save(packed, path)
	root.free()


func _add_box_mesh(parent: Node3D, node_name: String, size: Vector3, pos: Vector3, mat_key: String, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	var bm := BoxMesh.new()
	bm.size = size
	bm.material = _mat(mat_key)
	mi.mesh = bm
	mi.position = pos
	mi.rotation_degrees = rot_deg
	parent.add_child(mi)
	return mi


func _add_cyl_mesh(parent: Node3D, node_name: String, radius: float, height: float, pos: Vector3, mat_key: String, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	var cm := CylinderMesh.new()
	cm.top_radius = radius
	cm.bottom_radius = radius
	cm.height = height
	cm.radial_segments = 12
	cm.material = _mat(mat_key)
	mi.mesh = cm
	mi.position = pos
	mi.rotation_degrees = rot_deg
	parent.add_child(mi)
	return mi


func _add_box_collider(body: StaticBody3D, node_name: String, size: Vector3, pos: Vector3, rot_deg: Vector3 = Vector3.ZERO) -> void:
	var cs := CollisionShape3D.new()
	cs.name = node_name
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	cs.position = pos
	cs.rotation_degrees = rot_deg
	body.add_child(cs)


func _build_modules() -> void:
	# 1. Streetlight prefab (visual post + amber bulb + optional light)
	var lamp := Node3D.new()
	lamp.name = "OaklandStreetlight"
	_add_cyl_mesh(lamp, "BasePlinth", 0.22, 0.55, Vector3(0, 0.275, 0), "trim_black")
	_add_cyl_mesh(lamp, "Pole", 0.08, 4.4, Vector3(0, 2.4, 0), "trim_black")
	_add_box_mesh(lamp, "Arm", Vector3(0.08, 0.08, 0.9), Vector3(0, 4.55, 0.35), "trim_black")
	_add_box_mesh(lamp, "LanternCap", Vector3(0.38, 0.14, 0.38), Vector3(0, 4.72, 0.72), "trim_black")
	_add_box_mesh(lamp, "LanternGlass", Vector3(0.28, 0.28, 0.28), Vector3(0, 4.50, 0.72), "lamp_bulb")
	var omni := OmniLight3D.new()
	omni.name = "WarmPoolLight"
	omni.position = Vector3(0, 4.15, 0.72)
	omni.light_color = Color(0.98, 0.76, 0.38)
	omni.light_energy = 1.65
	omni.omni_range = 15.0
	omni.omni_attenuation = 1.4
	omni.shadow_enabled = false
	lamp.add_child(omni)
	_save_scene(lamp, "%s/oakland_streetlight.tscn" % MODULES_DIR)

	# 2. Street Signpost ("1929 GAME ST." + cross street)
	var sign_root := Node3D.new()
	sign_root.name = "OaklandStreetSign"
	_add_cyl_mesh(sign_root, "Post", 0.055, 3.3, Vector3(0, 1.65, 0), "trim_black")
	_add_box_mesh(sign_root, "PlateMain", Vector3(1.15, 0.22, 0.05), Vector3(0, 3.10, 0), "charcoal_facade")
	_add_box_mesh(sign_root, "PlateCross", Vector3(0.05, 0.22, 1.05), Vector3(0, 2.86, 0), "charcoal_facade")
	for dir_mult: float in [1.0, -1.0]:
		var lbl := Label3D.new()
		lbl.name = "LabelMain_%s" % ("F" if dir_mult > 0 else "B")
		lbl.text = "1929 GAME ST."
		lbl.font_size = 32
		lbl.pixel_size = 0.004
		lbl.modulate = Color(0.95, 0.80, 0.36)
		lbl.position = Vector3(0, 3.10, 0.032 * dir_mult)
		if dir_mult < 0:
			lbl.rotation_degrees = Vector3(0, 180, 0)
		sign_root.add_child(lbl)

		var lbl_c := Label3D.new()
		lbl_c.name = "LabelCross_%s" % ("R" if dir_mult > 0 else "L")
		lbl_c.text = "GRAND AVE"
		lbl_c.font_size = 30
		lbl_c.pixel_size = 0.004
		lbl_c.modulate = Color(0.95, 0.95, 0.92)
		lbl_c.position = Vector3(0.032 * dir_mult, 2.86, 0)
		lbl_c.rotation_degrees = Vector3(0, 90.0 if dir_mult > 0 else -90.0, 0)
		sign_root.add_child(lbl_c)
	_save_scene(sign_root, "%s/oakland_street_sign.tscn" % MODULES_DIR)

	# 3. 1929 Vintage Sedan Silhouette Prefabs (Navy, Maroon, Olive, Black)
	for pair: Array in [
		["oakland_parked_sedan_navy", "car_navy"],
		["oakland_parked_sedan_maroon", "car_maroon"],
		["oakland_parked_sedan_olive", "car_olive"],
		["oakland_parked_sedan_black", "car_black"]
	]:
		var car := Node3D.new()
		car.name = String(pair[0])
		var paint_key := String(pair[1])
		_add_box_mesh(car, "ChassisLower", Vector3(1.82, 0.62, 4.35), Vector3(0, 0.58, 0), paint_key)
		_add_box_mesh(car, "CabinUpper", Vector3(1.62, 0.68, 2.20), Vector3(0, 1.18, -0.10), paint_key)
		_add_box_mesh(car, "WindshieldGlass", Vector3(1.50, 0.50, 2.24), Vector3(0, 1.16, -0.10), "glass_dark")
		_add_box_mesh(car, "RadiatorGrille", Vector3(1.10, 0.52, 0.14), Vector3(0, 0.62, 2.16), "chrome")
		_add_box_mesh(car, "FrontBumper", Vector3(1.88, 0.14, 0.18), Vector3(0, 0.34, 2.25), "chrome")
		_add_box_mesh(car, "RearBumper", Vector3(1.88, 0.14, 0.18), Vector3(0, 0.34, -2.25), "chrome")
		_add_box_mesh(car, "HeadlightL", Vector3(0.22, 0.22, 0.14), Vector3(-0.62, 0.66, 2.18), "line_white")
		_add_box_mesh(car, "HeadlightR", Vector3(0.22, 0.22, 0.14), Vector3(0.62, 0.66, 2.18), "line_white")
		for wx: float in [-0.88, 0.88]:
			for wz: float in [1.36, -1.36]:
				_add_cyl_mesh(car, "Wheel_%d_%d" % [int(sign(wx)), int(sign(wz))], 0.34, 0.22, Vector3(wx, 0.34, wz), "trim_black", Vector3(0, 0, 90))
		_save_scene(car, "%s/%s.tscn" % [MODULES_DIR, String(pair[0])])

	# 4. Street Props: Fire Hydrant & Wooden Crate Cluster & Sidewalk Bench
	var hydrant := Node3D.new()
	hydrant.name = "OaklandHydrant"
	_add_cyl_mesh(hydrant, "Base", 0.20, 0.14, Vector3(0, 0.07, 0), "hydrant_red")
	_add_cyl_mesh(hydrant, "Body", 0.14, 0.66, Vector3(0, 0.44, 0), "hydrant_red")
	_add_box_mesh(hydrant, "Nozzles", Vector3(0.42, 0.14, 0.14), Vector3(0, 0.58, 0), "chrome")
	_add_cyl_mesh(hydrant, "Cap", 0.17, 0.12, Vector3(0, 0.80, 0), "chrome")
	_save_scene(hydrant, "%s/oakland_hydrant.tscn" % MODULES_DIR)

	var crates := Node3D.new()
	crates.name = "OaklandCrateCluster"
	_add_box_mesh(crates, "CrateA", Vector3(1.1, 0.9, 1.1), Vector3(-0.55, 0.45, 0.0), "wood_door")
	_add_box_mesh(crates, "CrateB", Vector3(0.95, 0.85, 0.95), Vector3(0.62, 0.425, 0.12), "wood_door", Vector3(0, 14, 0))
	_add_box_mesh(crates, "CrateTop", Vector3(0.85, 0.75, 0.85), Vector3(-0.35, 1.275, 0.0), "wood_door", Vector3(0, -8, 0))
	_save_scene(crates, "%s/oakland_crate_cluster.tscn" % MODULES_DIR)

	var trash_bin := Node3D.new()
	trash_bin.name = "OaklandTrashBin"
	_add_cyl_mesh(trash_bin, "Bin", 0.30, 0.95, Vector3(0, 0.475, 0), "trim_black")
	_add_cyl_mesh(trash_bin, "Rim", 0.32, 0.08, Vector3(0, 0.94, 0), "chrome")
	_save_scene(trash_bin, "%s/oakland_trash_bin.tscn" % MODULES_DIR)

	var bench := Node3D.new()
	bench.name = "OaklandBench"
	_add_box_mesh(bench, "Seat", Vector3(2.1, 0.09, 0.55), Vector3(0, 0.46, 0), "wood_door")
	_add_box_mesh(bench, "Back", Vector3(2.1, 0.46, 0.08), Vector3(0, 0.78, -0.24), "wood_door")
	_add_box_mesh(bench, "LegL", Vector3(0.10, 0.46, 0.54), Vector3(-0.88, 0.23, 0), "trim_black")
	_add_box_mesh(bench, "LegR", Vector3(0.10, 0.46, 0.54), Vector3(0.88, 0.23, 0), "trim_black")
	_save_scene(bench, "%s/oakland_bench.tscn" % MODULES_DIR)


func _build_buildings_spec() -> Array[Dictionary]:
	## Single source of truth for building footprints, heights, materials, and entrance facing direction.
	## Street faces sit along 1929 GAME ST. (|X| = 12..13) and Grand/Adams Aves (|Z| = 47).
	return [
		# NW Quadrant (X in [-45.5, -12.0], Z in [-45.5, -5.5])
		{
			"name": "BankCornerBuilding_NW",
			"pos": Vector3(-22.0, 0.18, -36.0),
			"size": Vector3(20.0, 14.0, 18.0),
			"body_mat": "limestone",
			"trim_mat": "charcoal_facade",
			"awning_mat": "",
			"sign_text": "OAKLAND TRUST & EXCHANGE",
			"face_dir": "east",
			"doors": 2,
			"floors": 3
		},
		{
			"name": "HaberdasheryRow_NW",
			"pos": Vector3(-19.5, 0.18, -16.5),
			"size": Vector3(15.0, 10.5, 19.0),
			"body_mat": "brick_warm",
			"trim_mat": "trim_black",
			"awning_mat": "awning_burgundy",
			"sign_text": "TELEGRAPH SUITS & SUNDRIES",
			"face_dir": "east",
			"doors": 2,
			"floors": 2
		},
		{
			"name": "BrickAnnex_NW",
			"pos": Vector3(-39.5, 0.18, -24.0),
			"size": Vector3(12.0, 9.5, 22.0),
			"body_mat": "brick_dark",
			"trim_mat": "charcoal_facade",
			"awning_mat": "",
			"sign_text": "",
			"face_dir": "west",
			"doors": 1,
			"floors": 2
		},
		# SW Quadrant (X in [-45.5, -12.0], Z in [5.5, 45.5])
		{
			"name": "CopperKettleDiner_SW",
			"pos": Vector3(-19.5, 0.18, 15.5),
			"size": Vector3(15.0, 8.5, 18.0),
			"body_mat": "charcoal_facade",
			"trim_mat": "gold_accent",
			"awning_mat": "awning_burgundy",
			"sign_text": "COPPER KETTLE DINER",
			"face_dir": "east",
			"doors": 1,
			"floors": 2
		},
		{
			"name": "UndergroundSocialClub_SW",
			"pos": Vector3(-21.5, 0.18, 35.5),
			"size": Vector3(19.0, 12.0, 19.0),
			"body_mat": "charcoal_facade",
			"trim_mat": "gold_accent",
			"awning_mat": "awning_forest",
			"sign_text": "THE UNDERWORLD CLUB",
			"face_dir": "east",
			"doors": 2,
			"floors": 3
		},
		{
			"name": "GarageWorkshop_SW",
			"pos": Vector3(-39.5, 0.18, 29.0),
			"size": Vector3(12.0, 7.5, 22.0),
			"body_mat": "brick_dark",
			"trim_mat": "trim_black",
			"awning_mat": "",
			"sign_text": "BAYSIDE AUTO WORKS",
			"face_dir": "west",
			"doors": 2,
			"floors": 1
		},
		# NE Quadrant (X in [12.0, 45.5], Z in [-45.5, -5.5]) -> Residential Brownstones & Corner Pharmacy
		{
			"name": "ApothecaryCorner_NE",
			"pos": Vector3(20.0, 0.18, -36.5),
			"size": Vector3(16.0, 11.5, 17.0),
			"body_mat": "brick_warm",
			"trim_mat": "limestone",
			"awning_mat": "awning_forest",
			"sign_text": "ADAMS CORNER APOTHECARY",
			"face_dir": "west",
			"doors": 1,
			"floors": 3
		},
		{
			"name": "BrownstoneWalkupA_NE",
			"pos": Vector3(19.0, 0.18, -16.5),
			"size": Vector3(14.0, 12.5, 19.0),
			"body_mat": "brick_dark",
			"trim_mat": "limestone",
			"awning_mat": "",
			"sign_text": "",
			"face_dir": "west",
			"doors": 2,
			"floors": 3,
			"residential": true
		},
		{
			"name": "ApartmentCourtyardRear_NE",
			"pos": Vector3(39.0, 0.18, -26.0),
			"size": Vector3(13.0, 12.0, 32.0),
			"body_mat": "slate_siding",
			"trim_mat": "limestone",
			"awning_mat": "",
			"sign_text": "",
			"face_dir": "east",
			"doors": 2,
			"floors": 3,
			"residential": true
		},
		# SE Quadrant (X in [12.0, 45.5], Z in [5.5, 45.5]) -> Residential Rowhouses + Freight Warehouse
		{
			"name": "ResidentialRowhouses_SE",
			"pos": Vector3(19.0, 0.18, 17.5),
			"size": Vector3(14.0, 11.5, 22.0),
			"body_mat": "brick_warm",
			"trim_mat": "limestone",
			"awning_mat": "",
			"sign_text": "",
			"face_dir": "west",
			"doors": 3,
			"floors": 3,
			"residential": true
		},
		{
			"name": "FreightWarehouse_SE",
			"pos": Vector3(28.5, 0.18, 38.0),
			"size": Vector3(33.0, 10.0, 14.0),
			"body_mat": "brick_dark",
			"trim_mat": "charcoal_facade",
			"awning_mat": "",
			"sign_text": "WEST COAST FREIGHT CO.",
			"face_dir": "south",
			"doors": 2,
			"floors": 2
		}
	]


func _build_streetlights_spec() -> Array[Dictionary]:
	return [
		{"pos": Vector3(-7.0, 0.18, -44.0), "rot": 90.0, "lit": true},
		{"pos": Vector3(-7.0, 0.18, -20.0), "rot": 90.0, "lit": true},
		{"pos": Vector3(-7.0, 0.18, 18.0), "rot": 90.0, "lit": true},
		{"pos": Vector3(-7.0, 0.18, 44.0), "rot": 90.0, "lit": false},
		{"pos": Vector3(7.0, 0.18, -44.0), "rot": -90.0, "lit": false},
		{"pos": Vector3(7.0, 0.18, -16.0), "rot": -90.0, "lit": true},
		{"pos": Vector3(7.0, 0.18, 22.0), "rot": -90.0, "lit": true},
		{"pos": Vector3(7.0, 0.18, 44.0), "rot": -90.0, "lit": true},
		{"pos": Vector3(-48.5, 0.18, -48.5), "rot": 135.0, "lit": false},
		{"pos": Vector3(48.5, 0.18, -48.5), "rot": -135.0, "lit": false},
		{"pos": Vector3(-48.5, 0.18, 48.5), "rot": 45.0, "lit": false},
		{"pos": Vector3(48.5, 0.18, 48.5), "rot": -45.0, "lit": false}
	]


func _build_cars_spec() -> Array[Dictionary]:
	return [
		{"scene": "oakland_parked_sedan_black", "pos": Vector3(-4.5, 0.0, -24.0), "rot": 0.0},
		{"scene": "oakland_parked_sedan_maroon", "pos": Vector3(-4.5, 0.0, 26.0), "rot": 0.0},
		{"scene": "oakland_parked_sedan_navy", "pos": Vector3(4.5, 0.0, -14.0), "rot": 180.0},
		{"scene": "oakland_parked_sedan_olive", "pos": Vector3(4.5, 0.0, 32.0), "rot": 180.0},
		{"scene": "oakland_parked_sedan_navy", "pos": Vector3(-24.0, 0.0, 54.5), "rot": 90.0}
	]


func _build_props_spec() -> Array[Dictionary]:
	return [
		{"type": "sign", "pos": Vector3(-7.0, 0.18, -49.5), "rot": 0.0},
		{"type": "sign", "pos": Vector3(7.0, 0.18, 49.5), "rot": 180.0},
		{"type": "hydrant", "pos": Vector3(-7.0, 0.18, -11.0), "rot": 0.0},
		{"type": "hydrant", "pos": Vector3(7.0, 0.18, 12.0), "rot": 0.0},
		{"type": "bin", "pos": Vector3(-11.0, 0.18, 9.5), "rot": 0.0},
		{"type": "bin", "pos": Vector3(11.0, 0.18, -9.5), "rot": 0.0},
		{"type": "bench", "pos": Vector3(11.2, 0.18, -21.0), "rot": -90.0},
		{"type": "bench", "pos": Vector3(11.2, 0.18, 16.0), "rot": -90.0},
		{"type": "crates", "pos": Vector3(-31.5, 0.18, -8.5), "rot": 0.0},
		{"type": "crates", "pos": Vector3(31.5, 0.18, 28.0), "rot": 18.0}
	]


func _sidewalk_quadrants() -> Array[Dictionary]:
	return [
		{"name": "NW_Sidewalk", "pos": Vector3(-29.5, 0.09, -28.5), "size": Vector3(47.0, 0.18, 49.0)},
		{"name": "SW_Sidewalk", "pos": Vector3(-29.5, 0.09, 28.5), "size": Vector3(47.0, 0.18, 49.0)},
		{"name": "NE_Sidewalk", "pos": Vector3(29.5, 0.09, -28.5), "size": Vector3(47.0, 0.18, 49.0)},
		{"name": "SE_Sidewalk", "pos": Vector3(29.5, 0.09, 28.5), "size": Vector3(47.0, 0.18, 49.0)}
	]


func _build_collision_scene(buildings: Array[Dictionary], lamps: Array[Dictionary], cars: Array[Dictionary], props: Array[Dictionary]) -> void:
	## Pure physics-only collision scene: zero MeshInstance3D, Material, Light3D, or WorldEnvironment!
	var col_root := Node3D.new()
	col_root.name = "OaklandBlockCollisionShell"

	var ground := StaticBody3D.new()
	ground.name = "GroundAndStreets"
	_add_box_collider(ground, "MainRoadFoundation", Vector3(120.0, 1.0, 120.0), Vector3(0.0, -0.5, 0.0))
	for sw: Dictionary in _sidewalk_quadrants():
		_add_box_collider(ground, String(sw["name"]), sw["size"], sw["pos"])
	col_root.add_child(ground)

	var b_body := StaticBody3D.new()
	b_body.name = "BuildingSolids"
	for b: Dictionary in buildings:
		var sz: Vector3 = b["size"]
		var base_pos: Vector3 = b["pos"]
		_add_box_collider(b_body, String(b["name"]), sz, base_pos + Vector3(0, sz.y * 0.5, 0))
		if bool(b.get("residential", false)):
			# Add low stoop collider in front of residential entrances
			var sign_x := -1.0 if String(b["face_dir"]) == "west" else 1.0
			_add_box_collider(b_body, String(b["name"]) + "_Stoop", Vector3(1.6, 0.45, sz.z * 0.55), base_pos + Vector3(sign_x * (sz.x * 0.5 + 0.8), 0.225, 0.0))
	col_root.add_child(b_body)

	var props_body := StaticBody3D.new()
	props_body.name = "PropsAndVehiclesCollision"
	var idx := 0
	for l: Dictionary in lamps:
		idx += 1
		var lp: Vector3 = l["pos"]
		_add_box_collider(props_body, "Lamp_%d" % idx, Vector3(0.45, 4.6, 0.45), lp + Vector3(0, 2.3, 0))
	idx = 0
	for c: Dictionary in cars:
		idx += 1
		var cp: Vector3 = c["pos"]
		_add_box_collider(props_body, "Car_%d" % idx, Vector3(1.90, 1.45, 4.45), cp + Vector3(0, 0.725, 0), Vector3(0, float(c["rot"]), 0))
	idx = 0
	for p: Dictionary in props:
		idx += 1
		var pp: Vector3 = p["pos"]
		var pt := String(p["type"])
		match pt:
			"sign":
				_add_box_collider(props_body, "Sign_%d" % idx, Vector3(0.28, 3.2, 0.28), pp + Vector3(0, 1.6, 0))
			"hydrant":
				_add_box_collider(props_body, "Hydrant_%d" % idx, Vector3(0.42, 0.85, 0.42), pp + Vector3(0, 0.425, 0))
			"bin":
				_add_box_collider(props_body, "Bin_%d" % idx, Vector3(0.62, 0.96, 0.62), pp + Vector3(0, 0.48, 0))
			"bench":
				_add_box_collider(props_body, "Bench_%d" % idx, Vector3(2.15, 0.90, 0.65), pp + Vector3(0, 0.45, 0), Vector3(0, float(p["rot"]), 0))
			"crates":
				_add_box_collider(props_body, "Crates_%d" % idx, Vector3(2.35, 1.65, 1.40), pp + Vector3(0, 0.825, 0), Vector3(0, float(p["rot"]), 0))
	col_root.add_child(props_body)

	var bounds := StaticBody3D.new()
	bounds.name = "WorldBoundaryWalls"
	_add_box_collider(bounds, "NorthWall", Vector3(122.0, 12.0, 1.0), Vector3(0, 5.5, -60.5))
	_add_box_collider(bounds, "SouthWall", Vector3(122.0, 12.0, 1.0), Vector3(0, 5.5, 60.5))
	_add_box_collider(bounds, "WestWall", Vector3(1.0, 12.0, 122.0), Vector3(-60.5, 5.5, 0))
	_add_box_collider(bounds, "EastWall", Vector3(1.0, 12.0, 122.0), Vector3(60.5, 5.5, 0))
	col_root.add_child(bounds)

	_save_scene(col_root, "%s/oakland_block_collision.tscn" % ROOT_DIR)


func _populate_building_facade(parent: Node3D, b: Dictionary) -> void:
	var b_node := Node3D.new()
	b_node.name = String(b["name"])
	var pos: Vector3 = b["pos"]
	var sz: Vector3 = b["size"]
	var face_dir := String(b["face_dir"])
	var floors := int(b["floors"])
	var body_mat := String(b["body_mat"])
	var trim_mat := String(b["trim_mat"])
	var awning_mat := String(b["awning_mat"])
	var is_res := bool(b.get("residential", false))

	b_node.position = pos
	# Main mass + parapet + plinth base
	_add_box_mesh(b_node, "Mass", sz, Vector3(0, sz.y * 0.5, 0), body_mat)
	_add_box_mesh(b_node, "StonePlinth", Vector3(sz.x + 0.25, 0.85, sz.z + 0.25), Vector3(0, 0.425, 0), trim_mat)
	_add_box_mesh(b_node, "RoofCornice", Vector3(sz.x + 0.55, 0.55, sz.z + 0.55), Vector3(0, sz.y - 0.15, 0), trim_mat)

	# Determine outward facade axis & span
	var outward := Vector3(1, 0, 0)
	var span_len := sz.z
	var half_depth := sz.x * 0.5
	var rot_y := 90.0
	match face_dir:
		"east":
			outward = Vector3(1, 0, 0)
			span_len = sz.z
			half_depth = sz.x * 0.5
			rot_y = 90.0
		"west":
			outward = Vector3(-1, 0, 0)
			span_len = sz.z
			half_depth = sz.x * 0.5
			rot_y = -90.0
		"south":
			outward = Vector3(0, 0, 1)
			span_len = sz.x
			half_depth = sz.z * 0.5
			rot_y = 0.0

	var facade := Node3D.new()
	facade.name = "FacadeDetail"
	facade.position = outward * (half_depth + 0.04)
	facade.rotation_degrees = Vector3(0, rot_y, 0)
	b_node.add_child(facade)

	# Ground-floor entrances & windows
	var door_count := int(b["doors"])
	var spacing := minf(5.5, (span_len - 4.0) / maxf(1.0, float(door_count)))
	for d: int in range(door_count):
		var dx := (float(d) - float(door_count - 1) * 0.5) * spacing
		_add_box_mesh(facade, "DoorFrame_%d" % d, Vector3(1.85, 2.75, 0.18), Vector3(dx, 1.38, 0.02), trim_mat)
		_add_box_mesh(facade, "DoorLeaf_%d" % d, Vector3(1.45, 2.45, 0.22), Vector3(dx, 1.24, 0.04), "wood_door")
		_add_box_mesh(facade, "Transom_%d" % d, Vector3(1.45, 0.42, 0.22), Vector3(dx, 2.72, 0.04), "window_warm")
		if is_res:
			_add_box_mesh(facade, "StoopSteps_%d" % d, Vector3(2.2, 0.42, 1.5), Vector3(dx, 0.21, 0.78), "limestone")
		else:
			# Flanking large commercial storefront shop windows
			var wx := dx + (2.3 if d == 0 else -2.3)
			if absf(wx) < span_len * 0.5 - 1.6:
				_add_box_mesh(facade, "ShopWin_%d" % d, Vector3(2.6, 2.2, 0.12), Vector3(wx, 1.65, 0.02), "window_warm")
				_add_box_mesh(facade, "ShopSill_%d" % d, Vector3(2.8, 0.18, 0.28), Vector3(wx, 0.52, 0.08), trim_mat)

	if not awning_mat.is_empty():
		_add_box_mesh(facade, "StoreAwning", Vector3(span_len * 0.74, 0.35, 1.65), Vector3(0, 3.25, 0.80), awning_mat, Vector3(14, 0, 0))

	var sign_txt := String(b.get("sign_text", ""))
	if not sign_txt.is_empty():
		_add_box_mesh(facade, "SignBoard", Vector3(minf(span_len * 0.72, 11.0), 0.85, 0.18), Vector3(0, 4.05, 0.08), "charcoal_facade")
		var s_lbl := Label3D.new()
		s_lbl.name = "FacadeSignText"
		s_lbl.text = sign_txt
		s_lbl.font_size = 40
		s_lbl.pixel_size = 0.006
		s_lbl.modulate = Color(0.95, 0.76, 0.30)
		s_lbl.position = Vector3(0, 4.05, 0.20)
		facade.add_child(s_lbl)

	# Upper floors window rows
	var col_count := int(clampi(int(span_len / 3.6), 2, 6))
	for fl: int in range(1, floors):
		var wy := 1.8 + float(fl) * 3.2
		if wy + 1.1 >= sz.y - 0.6:
			continue
		for c: int in range(col_count):
			var wx := (float(c) - float(col_count - 1) * 0.5) * ((span_len - 3.2) / maxf(1.0, float(col_count - 1)))
			var lit_win := ((fl + c) % 3) != 0
			_add_box_mesh(facade, "WinFrame_%d_%d" % [fl, c], Vector3(1.55, 2.05, 0.12), Vector3(wx, wy, 0.02), trim_mat)
			_add_box_mesh(facade, "WinGlass_%d_%d" % [fl, c], Vector3(1.25, 1.75, 0.16), Vector3(wx, wy, 0.03), "window_warm" if lit_win else "glass_dark")

	parent.add_child(b_node)


func _build_oakland_block_scene(
	buildings: Array[Dictionary],
	lamps: Array[Dictionary],
	cars: Array[Dictionary],
	props: Array[Dictionary]
) -> void:
	var block := Node3D.new()
	block.name = "OaklandBlock_01"

	# 1. Instance the headless-compatible shared collision shell cleanly inside the visual block!
	var col_scene := load("%s/oakland_block_collision.tscn" % ROOT_DIR) as PackedScene
	var col_inst := col_scene.instantiate()
	col_inst.name = "SharedCollision"
	block.add_child(col_inst)

	# 2. Roadways, sidewalks, curbs, alley cobblestones & crisp crosswalks
	var ground_vis := Node3D.new()
	ground_vis.name = "StreetsAndSidewalks"
	block.add_child(ground_vis)

	_add_box_mesh(ground_vis, "MainAsphaltBase", Vector3(120.0, 0.20, 120.0), Vector3(0, -0.10, 0), "asphalt")
	_add_box_mesh(ground_vis, "CanalAlleyWest", Vector3(47.0, 0.02, 8.0), Vector3(-29.5, 0.005, 0.0), "alley_cobble")
	_add_box_mesh(ground_vis, "CanalAlleyEast", Vector3(47.0, 0.02, 8.0), Vector3(29.5, 0.005, 0.0), "alley_cobble")
	_add_box_mesh(ground_vis, "SpawnCenterApron", Vector3(9.0, 0.015, 7.0), Vector3(0.0, 0.004, 0.0), "alley_cobble")

	for sw: Dictionary in _sidewalk_quadrants():
		var p: Vector3 = sw["pos"]
		var s: Vector3 = sw["size"]
		_add_box_mesh(ground_vis, String(sw["name"]) + "_Mesh", s, p, "concrete_sidewalk")
		# Curb edge accent strip
		_add_box_mesh(ground_vis, String(sw["name"]) + "_CurbEdge", Vector3(s.x + 0.08, 0.05, s.z + 0.08), Vector3(p.x, 0.16, p.z), "concrete_curb")

	# Lane center stripes on 1929 GAME ST. (north & south stretches)
	for seg_z: float in [-42.0, -34.0, -26.0, -18.0, 18.0, 26.0, 34.0, 42.0]:
		_add_box_mesh(ground_vis, "CenterDash_%d" % int(seg_z), Vector3(0.18, 0.01, 4.2), Vector3(0.0, 0.006, seg_z), "line_gold")

	# Crosswalks at North & South intersections + Central Alley crossing
	for cw_z: float in [-48.0, 48.0]:
		for cx: float in [-4.5, -2.7, -0.9, 0.9, 2.7, 4.5]:
			_add_box_mesh(ground_vis, "CW_NS_%d_%d" % [int(cw_z), int(cx * 10)], Vector3(0.65, 0.012, 3.2), Vector3(cx, 0.007, cw_z), "line_white")
	for cw_x: float in [-8.5, 8.5]:
		for cz: float in [-3.0, -1.5, 0.0, 1.5, 3.0]:
			_add_box_mesh(ground_vis, "CW_Alley_%d_%d" % [int(cw_x), int(cz * 10)], Vector3(2.4, 0.012, 0.55), Vector3(cw_x, 0.008, cz), "line_white")

	# 3. Modular Buildings
	var bld_group := Node3D.new()
	bld_group.name = "Buildings"
	block.add_child(bld_group)
	for b: Dictionary in buildings:
		_populate_building_facade(bld_group, b)

	# 4. Instanced Streetlights, Signs, Parked 1929 Vehicles & Props
	var props_group := Node3D.new()
	props_group.name = "StreetFurnitureAndVehicles"
	block.add_child(props_group)

	var lamp_scene := load("%s/oakland_streetlight.tscn" % MODULES_DIR) as PackedScene
	var sign_scene := load("%s/oakland_street_sign.tscn" % MODULES_DIR) as PackedScene
	var hydrant_scene := load("%s/oakland_hydrant.tscn" % MODULES_DIR) as PackedScene
	var crates_scene := load("%s/oakland_crate_cluster.tscn" % MODULES_DIR) as PackedScene
	var bin_scene := load("%s/oakland_trash_bin.tscn" % MODULES_DIR) as PackedScene
	var bench_scene := load("%s/oakland_bench.tscn" % MODULES_DIR) as PackedScene

	var i := 0
	for l: Dictionary in lamps:
		i += 1
		var li := lamp_scene.instantiate() as Node3D
		li.name = "Streetlight_%d" % i
		li.position = l["pos"]
		li.rotation_degrees = Vector3(0, float(l["rot"]), 0)
		var pool := li.get_node_or_null("WarmPoolLight") as OmniLight3D
		if pool != null:
			pool.visible = bool(l["lit"])
		props_group.add_child(li)

	i = 0
	for c: Dictionary in cars:
		i += 1
		var cs := load("%s/%s.tscn" % [MODULES_DIR, String(c["scene"])]) as PackedScene
		var ci := cs.instantiate() as Node3D
		ci.name = "ParkedCar_%d" % i
		ci.position = c["pos"]
		ci.rotation_degrees = Vector3(0, float(c["rot"]), 0)
		props_group.add_child(ci)

	i = 0
	for p: Dictionary in props:
		i += 1
		var src: PackedScene = null
		match String(p["type"]):
			"sign":
				src = sign_scene
			"hydrant":
				src = hydrant_scene
			"crates":
				src = crates_scene
			"bin":
				src = bin_scene
			"bench":
				src = bench_scene
		if src != null:
			var pi := src.instantiate() as Node3D
			pi.name = "Prop_%s_%d" % [String(p["type"]).capitalize(), i]
			pi.position = p["pos"]
			pi.rotation_degrees = Vector3(0, float(p["rot"]), 0)
			props_group.add_child(pi)

	# 5. Authoritative Spawn Point & Future Expansion / NPC / Mission Placement Sockets
	var markers := Node3D.new()
	markers.name = "DesignSocketsAndSpawns"
	block.add_child(markers)

	var spawn_m := Marker3D.new()
	spawn_m.name = "DefaultSpawn"
	spawn_m.position = OaklandBlockSpec.DEFAULT_SPAWN_POS
	markers.add_child(spawn_m)

	for npc_spec: Array in [
		["FutureNPC_DinerGreeter", Vector3(-11.2, 0.18, 15.5)],
		["FutureNPC_ClubDoorman", Vector3(-11.2, 0.18, 35.5)],
		["FutureNPC_ApothecaryClerk", Vector3(11.2, 0.18, -36.5)],
		["FutureNPC_CourtyardContact", Vector3(29.0, 0.18, 22.0)],
		["FutureMission_WarehouseDock", Vector3(28.5, 0.18, 46.5)]
	]:
		var nm := Marker3D.new()
		nm.name = String(npc_spec[0])
		nm.position = npc_spec[1]
		markers.add_child(nm)

	for exp_spec: Array in [
		["ExpansionNorth", Vector3(0.0, 0.0, -60.0)],
		["ExpansionSouth", Vector3(0.0, 0.0, 60.0)],
		["ExpansionWest", Vector3(-60.0, 0.0, 0.0)],
		["ExpansionEast", Vector3(60.0, 0.0, 0.0)]
	]:
		var em := Marker3D.new()
		em.name = String(exp_spec[0])
		em.position = exp_spec[1]
		markers.add_child(em)

	_save_scene(block, "%s/oakland_block.tscn" % ROOT_DIR)


func _build_oakland_world_scene() -> void:
	var world := Node3D.new()
	world.name = "OaklandWorld"

	# Compatibility-tuned evening / urban twilight atmosphere
	var env := Environment.new()
	var sky := Sky.new()
	var psky := ProceduralSkyMaterial.new()
	psky.sky_top_color = Color(0.055, 0.072, 0.115)
	psky.sky_horizon_color = Color(0.24, 0.19, 0.16)
	psky.ground_bottom_color = Color(0.035, 0.035, 0.042)
	psky.ground_horizon_color = Color(0.14, 0.13, 0.13)
	psky.sun_angle_max = 18.0
	sky.sky_material = psky
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.45
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true
	env.fog_light_color = Color(0.18, 0.16, 0.15)
	env.fog_density = 0.0045
	var env_path := "%s/oakland_env.tres" % ROOT_DIR
	ResourceSaver.save(env, env_path)

	var we := WorldEnvironment.new()
	we.name = "WorldEnvironment"
	we.environment = load(env_path) as Environment
	world.add_child(we)

	var sun := DirectionalLight3D.new()
	sun.name = "DuskKeyLight"
	sun.rotation_degrees = Vector3(-34.0, 38.0, 0.0)
	sun.light_color = Color(0.96, 0.80, 0.58)
	sun.light_energy = 1.05
	sun.shadow_enabled = true
	world.add_child(sun)

	var blocks := Node3D.new()
	blocks.name = "CityGridBlocks"
	world.add_child(blocks)
	var block_scene := load("%s/oakland_block.tscn" % ROOT_DIR) as PackedScene
	var b0 := block_scene.instantiate()
	b0.name = "Block_0_0"
	blocks.add_child(b0)

	_save_scene(world, "%s/oakland_world.tscn" % ROOT_DIR)


func _build_offline_dev_preview_scene() -> void:
	## OFFLINE-ONLY editor & visual block explorer scene.
	## Must NEVER be used as an online client fallback in scenes/boot/main.tscn.
	var prev := Node3D.new()
	prev.name = "OaklandOfflineDevPreview"

	var world_scene := load("%s/oakland_world.tscn" % ROOT_DIR) as PackedScene
	var world_inst := world_scene.instantiate()
	world_inst.name = "OaklandWorld"
	prev.add_child(world_inst)

	var cam := Camera3D.new()
	cam.name = "DevPreviewCamera"
	cam.position = Vector3(0.0, 4.5, 18.0)
	cam.rotation_degrees = Vector3(-12.0, 0.0, 0.0)
	cam.fov = 68.0
	cam.set_script(load("res://scripts/client/dev/oakland_dev_preview_camera.gd"))
	prev.add_child(cam)

	var hud := CanvasLayer.new()
	hud.name = "DevPreviewBanner"
	var pnl := PanelContainer.new()
	pnl.name = "OverlayCard"
	pnl.position = Vector2(18, 18)
	var lbl := Label.new()
	lbl.name = "HelpText"
	lbl.text = "OFFLINE DEV PREVIEW — 1929 GAME ST. (OAKLAND BLOCK 120m x 120m)\nWASD: Move | Q/E: Down/Up | Right-Mouse Drag: Look | Shift: Fast | R: Reset to Spawn"
	pnl.add_child(lbl)
	hud.add_child(pnl)
	prev.add_child(hud)

	_save_scene(prev, "%s/oakland_dev_preview.tscn" % ROOT_DIR)


func _build_all() -> void:
	print("=== Generating Phase 3 Milestone 2 Oakland Block Scenes ===")
	_ensure_dirs()
	_init_materials()
	var buildings := _build_buildings_spec()
	var lamps := _build_streetlights_spec()
	var cars := _build_cars_spec()
	var props := _build_props_spec()

	_build_modules()
	_build_collision_scene(buildings, lamps, cars, props)
	_build_oakland_block_scene(buildings, lamps, cars, props)
	_build_oakland_world_scene()
	_build_offline_dev_preview_scene()
	print("OAKLAND BLOCK SCENES GENERATED SUCCESSFULLY.")
	quit(0)
