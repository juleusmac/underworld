# ==============================================================================
# GraphicsUpgrade.gd
# Place in your Godot 4.x project folder.
# Usage: GraphicsUpgrade.apply_upgrades(self) in _ready() of main Oakland scene.
# ==============================================================================

class_name GraphicsUpgrade
extends Node

static func apply_upgrades(root: Node) -> void:
	for child in root.get_children():
		if child is WorldEnvironment or child is DirectionalLight3D:
			child.queue_free()

	var env := Environment.new()
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color("#1E4B7A")
	sky_mat.sky_horizon_color = Color("#E89B5A")
	sky_mat.ground_bottom_color = Color("#242220")
	sky_mat.ground_horizon_color = Color("#8C6A4A")
	sky_mat.sun_angle_max = 32.0
	sky.sky_material = sky_mat

	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 0.65

	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.08
	env.ssao_enabled = true
	env.ssao_radius = 1.8
	env.ssao_intensity = 1.6
	env.glow_enabled = true
	env.glow_intensity = 0.45
	env.glow_bloom = 0.15
	env.fog_enabled = true
	env.fog_light_color = Color("#D99B66")
	env.fog_density = 0.0012
	env.fog_sky_affect = 0.35

	var world_env := WorldEnvironment.new()
	world_env.name = "OaklandWorldEnvironment"
	world_env.environment = env
	root.add_child(world_env)

	var sun := DirectionalLight3D.new()
	sun.name = "OaklandSun"
	sun.light_color = Color("#FFE3BD")
	sun.light_energy = 1.65
	sun.shadow_enabled = true
	sun.shadow_bias = 0.03
	sun.directional_shadow_max_distance = 450.0
	sun.rotation_degrees = Vector3(-28.0, 42.0, 0.0)
	root.add_child(sun)

	_upgrade_scene_materials(root)

static func _upgrade_scene_materials(node: Node) -> void:
	if node is MeshInstance3D:
		var mat: StandardMaterial3D = node.get_active_material(0) as StandardMaterial3D
		if mat != null:
			var n_lower := node.name.to_lower()
			if "road" in n_lower or "street" in n_lower or "asphalt" in n_lower:
				mat.roughness = 0.88
				mat.metallic = 0.02
			elif "building" in n_lower or "tower" in n_lower:
				mat.roughness = 0.62
				mat.metallic = 0.12
			elif "water" in n_lower or "lake" in n_lower:
				mat.roughness = 0.08
				mat.metallic = 0.85
			elif "car" in n_lower or "vehicle" in n_lower:
				mat.clearcoat_enabled = true
				mat.clearcoat = 0.85
				mat.clearcoat_roughness = 0.12

	for child in node.get_children():
		_upgrade_scene_materials(child)