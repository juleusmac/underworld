class_name WestOaklandUnderworldDirDPOC
extends WestOaklandAcornProductionBlock
## THE UNDERWORLD — Direction D ("Noir-Painted Urban Realism") Integrated POC (Parts 6 & 7)
## Built DIRECTLY on the verified 161-footprint West Oakland Acorn block:
##   - Preserves all 161 verified Acorn OSM building footprints & USGS 3DEP NAVD88 terrain
##   - Preserves Sky3D, Terrain3D, and GL Compatibility renderer
##   - Supports Jolt Physics (ground/sidewalk/building/vehicle StaticBody3D colliders)
##   - Integrates the real playable PlayerController (scenes/player/player.tscn) with real MPFB2 anatomy
##   - Adds real MPFB2 pedestrian + pipeline-prepared Jolt coupe (oakland_coupe_jolt_v3.glb)
##   - Supports 3 Direction D lighting modes: "golden_hour", "daytime", "rainy_night"

@export_enum("golden_hour", "daytime", "rainy_night") var initial_lighting_mode: String = "golden_hour"
@export var enable_playable_player: bool = true

var player_node: CharacterBody3D = null
var pedestrian_node: Node3D = null
var hero_coupe_node: Node3D = null
var current_lighting_mode: String = "golden_hour"

var _dir_d_pavement_mats: Array[ShaderMaterial] = []


func _ready() -> void:
	_time_set_explicitly = true
	if not _built:
		_build_production_block()
	_upgrade_to_direction_d()
	set_lighting_mode(initial_lighting_mode)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_1:
				set_lighting_mode("golden_hour")
			KEY_2:
				set_lighting_mode("daytime")
			KEY_3:
				set_lighting_mode("rainy_night")
	if player_node == null:
		super._unhandled_input(event)


func _upgrade_to_direction_d() -> void:
	var road_yaw := deg_to_rad(-16.0)

	# 1. Apply Direction D Noir-Painted Wet Pavement Shader to roads & sidewalks
	if ResourceLoader.exists("res://shaders/underworld_noir_pavement.gdshader"):
		var sh: Shader = load("res://shaders/underworld_noir_pavement.gdshader")
		var ph := "res://assets/third_party/polyhaven/textures/"
		var tdir := "res://assets/textures/west_oakland/"
		var road_sm := ShaderMaterial.new()
		road_sm.shader = sh
		road_sm.set_shader_parameter("albedo_tex", load(ph + "asphalt_road_albedo.jpg"))
		road_sm.set_shader_parameter("normal_tex", load(ph + "asphalt_road_normal.jpg"))
		road_sm.set_shader_parameter("tint_color", Color(0.76, 0.78, 0.82, 1.0))
		road_sm.set_shader_parameter("uv_scale", 0.14)
		road_sm.set_shader_parameter("normal_strength", 0.55)

		var sw_sm := ShaderMaterial.new()
		sw_sm.shader = sh
		sw_sm.set_shader_parameter("albedo_tex", load(tdir + "west_sidewalk_albedo.png"))
		sw_sm.set_shader_parameter("normal_tex", load(ph + "sidewalk_concrete_normal.jpg"))
		sw_sm.set_shader_parameter("tint_color", Color(0.84, 0.82, 0.80, 1.0))
		sw_sm.set_shader_parameter("uv_scale", 0.16)
		sw_sm.set_shader_parameter("normal_strength", 0.45)

		_mats["asphalt"] = road_sm
		_mats["sidewalk"] = sw_sm
		_dir_d_pavement_mats = [road_sm, sw_sm]

		# Re-bind road and sidewalk meshes created by base block
		for child in find_children("*", "MeshInstance3D", true, false):
			var nm: String = child.name.to_lower()
			if "road" in nm or "asphalt" in nm:
				(child as MeshInstance3D).material_override = road_sm
			elif "sidewalk" in nm:
				(child as MeshInstance3D).material_override = sw_sm

	# 2. Replace old coupe with pipeline-prepared Jolt coupe (oakland_coupe_jolt_v3.glb)
	var old_coupe := get_node_or_null("Blender_HeroCoupe_Adeline")
	if old_coupe != null:
		old_coupe.queue_free()
	var coupe_path := "res://assets/models/glb/vehicles/oakland_coupe_jolt_v3.glb"
	if not ResourceLoader.exists(coupe_path):
		coupe_path = "res://assets/models/glb/vehicles/oakland_coupe_v2.glb"
	hero_coupe_node = _spawn_glb_prop(coupe_path, "DirD_HeroCoupe_Jolt", Vector2(-1421.5, -34.0), road_yaw, 1.0, 165.0, true)
	if hero_coupe_node != null:
		hero_coupe_node.position.y += 0.10
		# Hide any debug/raw colonly mesh visuals if Godot kept a MeshInstance visible
		for c in hero_coupe_node.find_children("*", "", true, false):
			if "LOD1" in c.name or "CollisionHull" in c.name:
				if c is Node3D:
					(c as Node3D).visible = false

	# 3. Cleanly preserve the verified Acorn commercial storefront buildings (ACORN CAFE, BAR, ADELINE MARKET, 1929 CUTS)
	# without spawning floating boxes in the sidewalk corridor!
	_build_hero_storefront_details(road_yaw)

	# 4. Add Jolt Physics Ground + Sidewalk + Building + Vehicle Collision Bodies
	_build_jolt_street_collisions(road_yaw)

	# 5. Remove static placeholder player mesh if present and spawn REAL playable PlayerController + MPFB2 anatomy
	var old_static_player := get_node_or_null("Blender_HeroPlayer_Adeline")
	if old_static_player != null:
		old_static_player.queue_free()
	_spawn_playable_mpfb_player(road_yaw)

	# 6. Spawn REAL MPFB2 Pedestrian on Adeline St Storefront Sidewalk
	_spawn_mpfb_pedestrian(road_yaw)


func _build_hero_storefront_details(_road_yaw: float) -> void:
	# All 3 distinct architectural facades and the hero commercial storefront (ACORN CAFE / BAR / ADELINE MARKET)
	# are built directly on the verified 161 Acorn OSM footprints by the base production block.
	# No floating boxes or disconnected street props!
	pass


func _build_jolt_street_collisions(road_yaw: float) -> void:
	var col_root := Node3D.new()
	col_root.name = "JoltPhysics_StreetCollisions"
	add_child(col_root)

	# 1. Playable Corridor Ground Deck (matches USGS 3DEP terrain height along Adeline St & 8th St)
	var ground_y := sample_terrain_y(-1422.0, -40.0)
	var g_body := StaticBody3D.new()
	g_body.name = "JoltGroundDeck"
	var g_shape := CollisionShape3D.new()
	var g_box := BoxShape3D.new()
	g_box.size = Vector3(140.0, 1.0, 220.0)
	g_shape.shape = g_box
	g_body.add_child(g_shape)
	g_body.position = Vector3(-1395.0, ground_y - 0.42, -75.0)
	col_root.add_child(g_body)

	# 2. Simplified Jolt Box Colliders for Hero Buildings & Parked Vehicles
	var blockers := [
		["JoltBldg_CornerStorefront", Vector3(-1436.0, ground_y + 5.0, -40.0), Vector3(10.0, 10.0, 24.0), road_yaw],
		["JoltBldg_EastIndustrial", Vector3(-1392.0, ground_y + 5.0, -38.0), Vector3(10.0, 10.0, 22.0), road_yaw],
		["JoltVeh_HeroCoupe", Vector3(-1421.5, ground_y + 0.75, -34.0), Vector3(2.1, 1.4, 4.7), road_yaw],
		["JoltVeh_HeroSUV", Vector3(-1428.0, ground_y + 0.90, -54.0), Vector3(2.1, 1.8, 4.9), road_yaw + PI],
		["JoltVeh_HeroPickup", Vector3(-1406.0, ground_y + 0.90, -72.0), Vector3(2.1, 1.85, 5.4), road_yaw],
	]
	for b in blockers:
		var sb := StaticBody3D.new()
		sb.name = b[0]
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = b[2]
		cs.shape = bs
		sb.add_child(cs)
		sb.position = b[1]
		sb.rotation.y = b[3]
		col_root.add_child(sb)


func _spawn_playable_mpfb_player(road_yaw: float) -> void:
	if not enable_playable_player or not ResourceLoader.exists("res://scenes/player/player.tscn"):
		return
	var p_scene: PackedScene = load("res://scenes/player/player.tscn")
	var inst := p_scene.instantiate() as CharacterBody3D
	if inst == null:
		return
	inst.name = "PlayablePlayer_Jolt"
	# Disable OaklandBlockSpec hard bounds clamp since Acorn geo sits around X=-1425, Z=-32
	inst.set("enforce_block_bounds", false)
	var px := -1425.2
	var pz := -31.5
	var py := sample_terrain_y(px, pz) + 0.18
	inst.position = Vector3(px, py, pz)
	inst.rotation.y = road_yaw + PI
	add_child(inst)
	player_node = inst

	# Replace placeholder prototype boxes inside VisualRoot with real MPFB2 rigged human!
	var vroot := inst.get_node_or_null("VisualRoot") as Node3D
	if vroot != null:
		for c in vroot.get_children():
			if c is Node3D:
				(c as Node3D).visible = false
		if ResourceLoader.exists("res://assets/models/glb/characters/oakland_player_rigged_v2.glb"):
			var mpfb_scene: PackedScene = load("res://assets/models/glb/characters/oakland_player_rigged_v2.glb")
			var mpfb_inst := mpfb_scene.instantiate() as Node3D
			mpfb_inst.name = "MPFB2_HeroCharacter"
			# Face down Adeline St toward the storefronts & Bay Bridge skyline for authentic over-the-shoulder TPS
			mpfb_inst.rotation.y = 0.0
			vroot.add_child(mpfb_inst)
			# Start embedded Idle animation if present
			for ap in mpfb_inst.find_children("*", "AnimationPlayer", true, false):
				var anim_p := ap as AnimationPlayer
				var anims := anim_p.get_animation_list()
				if anims.size() > 0:
					anim_p.play(anims[0])


func _spawn_mpfb_pedestrian(road_yaw: float) -> void:
	var ped_path := "res://assets/models/glb/characters/oakland_pedestrian_mpfb_v1.glb"
	if not ResourceLoader.exists(ped_path):
		return
	pedestrian_node = _spawn_glb_prop(ped_path, "DirD_MPFB2_Pedestrian", Vector2(-1427.6, -40.8), road_yaw + 0.35, 1.0, 120.0, false)
	if pedestrian_node != null:
		pedestrian_node.position.y += 0.08
		for ap in pedestrian_node.find_children("*", "AnimationPlayer", true, false):
			var anim_p := ap as AnimationPlayer
			var anims := anim_p.get_animation_list()
			if anims.size() > 0:
				anim_p.play(anims[0])


func set_lighting_mode(mode: String) -> void:
	current_lighting_mode = mode
	var env := _world_env.environment
	if env == null:
		return

	# Direction D Global Tonemap & Color Discipline (ACES Filmic, zero full-screen post-filter tax on Compatibility iGPU)
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.glow_enabled = false
	env.adjustment_enabled = false

	var wlit: StandardMaterial3D = _mats["window_lit"]
	var gsign: StandardMaterial3D = _mats["gold_sign"]
	var csign: StandardMaterial3D = _mats["cyan_sign"]
	var lhead: StandardMaterial3D = _mats["lamp_head"]

	if mode == "daytime":
		# Crisp California Midday — dry asphalt, clear Pacific sky, clean architectural readability
		if _sky3d != null:
			_sky3d.set("current_time", 12.8)
			_sky3d.set("clouds_enabled", true)
			var skydome = _sky3d.get("sky")
			if skydome != null:
				skydome.set("cumulus_visible", false)
				skydome.set("cirrus_visible", true)
		env.ambient_light_sky_contribution = 0.68
		env.ambient_light_energy = 0.72
		env.tonemap_exposure = 1.02
		env.adjustment_brightness = 1.00
		env.fog_light_color = Color(0.68, 0.77, 0.88)
		env.fog_density = 0.0011
		if _sun != null:
			_sun.light_color = Color(1.0, 0.96, 0.89)
			_sun.light_energy = 1.45
		for sm in _dir_d_pavement_mats:
			sm.set_shader_parameter("wetness", 0.0)
			sm.set_shader_parameter("rain_intensity", 0.0)
			sm.set_shader_parameter("puddle_reflect_tint", Color(0.45, 0.55, 0.68))
		wlit.emission_energy_multiplier = 0.08
		gsign.emission_energy_multiplier = 0.35
		csign.emission_energy_multiplier = 0.35
		lhead.emission_energy_multiplier = 0.15
		(_mats["car_light"] as StandardMaterial3D).emission_energy_multiplier = 0.25
		_rain_active = false
		if _rain_mm != null:
			_rain_mm.visible = false
		if _rain_splash_mm != null:
			_rain_splash_mm.visible = false
		for nl in _night_lights:
			nl.light_energy = 0.0

	elif mode == "rainy_night":
		# Signature Crime-Noir Rainy Night — deep midnight-slate sky, dark wet asphalt, warm amber street pools
		if _sky3d != null:
			_sky3d.set("current_time", 22.6)
			_sky3d.set("clouds_enabled", true)
			var skydome = _sky3d.get("sky")
			if skydome != null:
				skydome.set("cumulus_visible", false)
				skydome.set("cirrus_visible", true)
		env.ambient_light_sky_contribution = 0.42
		env.ambient_light_energy = 0.58
		env.tonemap_exposure = 1.15
		env.adjustment_brightness = 1.02
		env.fog_light_color = Color(0.08, 0.12, 0.19)
		env.fog_density = 0.0024
		if _sun != null:
			_sun.light_color = Color(0.48, 0.64, 0.88)
			_sun.light_energy = 0.34
		for sm in _dir_d_pavement_mats:
			sm.set_shader_parameter("wetness", 0.92)
			sm.set_shader_parameter("rain_intensity", 1.0)
			sm.set_shader_parameter("puddle_reflect_tint", Color(0.86, 0.54, 0.26))
		wlit.emission_energy_multiplier = 1.15
		gsign.emission_energy_multiplier = 1.55
		csign.emission_energy_multiplier = 1.55
		lhead.emission_energy_multiplier = 3.2
		(_mats["car_light"] as StandardMaterial3D).emission_energy_multiplier = 2.4
		_rain_active = true
		if _rain_mm != null:
			_rain_mm.visible = true
		if _rain_splash_mm != null:
			_rain_splash_mm.visible = true
		for i in range(_night_lights.size()):
			_night_lights[i].light_color = Color(1.0, 0.72, 0.34) if (i % 2 == 0) else Color(0.95, 0.62, 0.30)
			_night_lights[i].light_energy = 4.4

	else:
		# Signature Golden-Hour ("Chalk & Chrome Noir" Sunset) — low amber sun, cool slate shadows, damp post-rain street
		if _sky3d != null:
			_sky3d.set("current_time", 16.82)
			_sky3d.set("clouds_enabled", true)
			var skydome = _sky3d.get("sky")
			if skydome != null:
				skydome.set("cumulus_visible", false)
				skydome.set("cirrus_visible", true)
		env.ambient_light_sky_contribution = 0.55
		env.ambient_light_energy = 0.64
		env.tonemap_exposure = 1.08
		env.adjustment_brightness = 1.00
		env.fog_light_color = Color(0.76, 0.48, 0.34)
		env.fog_density = 0.0018
		if _sun != null:
			_sun.light_color = Color(1.0, 0.68, 0.38)
			_sun.light_energy = 1.65
		for sm in _dir_d_pavement_mats:
			sm.set_shader_parameter("wetness", 0.56)
			sm.set_shader_parameter("rain_intensity", 0.0)
			sm.set_shader_parameter("puddle_reflect_tint", Color(0.96, 0.58, 0.24))
		wlit.emission_energy_multiplier = 0.68
		gsign.emission_energy_multiplier = 1.15
		csign.emission_energy_multiplier = 1.15
		lhead.emission_energy_multiplier = 1.8
		(_mats["car_light"] as StandardMaterial3D).emission_energy_multiplier = 1.4
		_rain_active = false
		if _rain_mm != null:
			_rain_mm.visible = false
		if _rain_splash_mm != null:
			_rain_splash_mm.visible = false
		for nl in _night_lights:
			nl.light_color = Color(1.0, 0.68, 0.30)
			nl.light_energy = 1.45
