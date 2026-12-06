extends SceneTree

# Builds reusable Godot 4.7.2 Compatibility PBR Material Library (.tres) for Oakland & Chicago
# using verified CC0 Poly Haven & ambientCG scanned texture sets.

const OUT_DIR := "res://assets/materials/oakland_chicago_pbr/"

func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	var ph := "res://assets/third_party/polyhaven/textures/"
	var acg := "res://assets/third_party/ambientcg/textures/"

	var specs := [
		["mat_oakland_red_brick.tres", Color(0.96, 0.92, 0.88), 0.90, 0.0, ph + "red_brick_albedo.jpg", ph + "red_brick_normal.jpg", ph + "red_brick_arm.jpg", 1.15],
		["mat_oakland_clean_stucco.tres", Color(0.94, 0.91, 0.85), 0.88, 0.0, ph + "clean_plaster_albedo.jpg", ph + "clean_plaster_normal.jpg", ph + "clean_plaster_arm.jpg", 0.72],
		["mat_oakland_slate_siding.tres", Color(0.92, 0.95, 0.98), 0.84, 0.0, ph + "slate_siding_albedo.jpg", ph + "slate_siding_normal.jpg", ph + "slate_siding_arm.jpg", 0.95],
		["mat_oakland_concrete_panel.tres", Color(0.90, 0.90, 0.88), 0.85, 0.0, ph + "concrete_panel_albedo.jpg", ph + "concrete_panel_normal.jpg", ph + "concrete_panel_arm.jpg", 0.90],
		["mat_chicago_urban_brick.tres", Color(0.94, 0.90, 0.86), 0.90, 0.0, acg + "acg_urban_brick_Bricks075A_1K-JPG_Color.jpg", acg + "acg_urban_brick_Bricks075A_1K-JPG_NormalGL.jpg", "", 1.10],
		["mat_chicago_weathered_concrete.tres", Color(0.88, 0.88, 0.86), 0.86, 0.0, acg + "acg_weathered_concrete_Concrete034_1K-JPG_Color.jpg", acg + "acg_weathered_concrete_Concrete034_1K-JPG_NormalGL.jpg", "", 0.85],
		["mat_city_cracked_asphalt.tres", Color(1.25, 1.28, 1.34), 0.62, 0.12, ph + "asphalt_road_albedo.jpg", ph + "asphalt_road_normal.jpg", "", 0.60],
		["mat_city_painted_metal.tres", Color(0.86, 0.88, 0.90), 0.54, 0.68, ph + "painted_metal_shutter_albedo.jpg", ph + "painted_metal_shutter_normal.jpg", ph + "painted_metal_shutter_arm.jpg", 0.85],
		["mat_city_corrugated_roof.tres", Color(0.42, 0.43, 0.45), 0.82, 0.24, ph + "metal_roof_trim_albedo.jpg", ph + "metal_roof_trim_normal.jpg", ph + "metal_roof_trim_arm.jpg", 0.70],
		["mat_city_courtyard_grass.tres", Color(1.12, 1.18, 1.06), 0.94, 0.0, ph + "courtyard_grass_albedo.jpg", ph + "courtyard_grass_normal.jpg", "", 0.75],
	]

	var saved := 0
	for s in specs:
		var m := StandardMaterial3D.new()
		m.albedo_color = s[1]
		m.roughness = s[2]
		m.metallic = s[3]
		if s[4] != "" and ResourceLoader.exists(s[4]):
			m.albedo_texture = load(s[4])
		if s[5] != "" and ResourceLoader.exists(s[5]):
			m.normal_enabled = true
			m.normal_texture = load(s[5])
			m.normal_scale = s[7]
		if s[6] != "" and ResourceLoader.exists(s[6]):
			var arm: Texture2D = load(s[6])
			m.ao_enabled = true
			m.ao_texture = arm
			m.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
			m.ao_light_affect = 0.35
			m.roughness_texture = arm
			m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
		var err := ResourceSaver.save(m, OUT_DIR + s[0])
		if err == OK:
			saved += 1
	print("PBR_MAT_LIB_OK saved=%d dir=%s" % [saved, OUT_DIR])
	quit(0)
