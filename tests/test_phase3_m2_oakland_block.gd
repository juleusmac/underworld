extends SceneTree
## Automated verification suite for Phase 3 Milestone 2: First Oakland 3D Block.
## Verifies OaklandBlockSpec alignment, pure headless physics collision shell,
## modular Oakland prefabs, sockets/spawns, physics raycasts, and strict separation
## from online-only scenes/boot/main.tscn.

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


func _free_node(node: Node) -> void:
	if node != null and is_instance_valid(node):
		if node.get_parent() != null:
			node.get_parent().remove_child(node)
		node.free()


func _ray(space: PhysicsDirectSpaceState3D, from_pos: Vector3, to_pos: Vector3) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(from_pos, to_pos)
	return space.intersect_ray(query)


func _run() -> void:
	print("=== Test Phase 3 Milestone 2: Oakland 3D Block & Shared Collision ===")

	# 1. Verify OaklandBlockSpec dimensions & spawn alignment with CitySpawnContract
	_assert(is_equal_approx(OaklandBlockSpec.BLOCK_WIDTH_M, 120.0) and is_equal_approx(OaklandBlockSpec.BLOCK_DEPTH_M, 120.0), "Oakland block dimensions must be 120m x 120m")
	_assert(is_equal_approx(OaklandBlockSpec.BLOCK_HALF_EXTENT_M, 60.0), "Oakland block half extent must be 60.0m")
	_assert(OaklandBlockSpec.DEFAULT_SPAWN_POS == Vector3(0.0, 0.5, 0.0), "Default spawn pos must be (0, 0.5, 0)")
	var contract_spawn: Vector3 = CitySpawnContract.DEFAULT_CITY_SPAWN_POSITIONS.get("oakland", Vector3.ZERO)
	_assert(OaklandBlockSpec.DEFAULT_SPAWN_POS == contract_spawn, "Spec spawn must match CitySpawnContract oakland default")
	_assert(OaklandBlockSpec.is_position_within_block(Vector3(0.0, 0.5, 0.0)), "Origin must be inside block bounds")
	_assert(not OaklandBlockSpec.is_position_within_block(Vector3(65.0, 0.5, 0.0)), "Outside X=65 must be out of bounds")
	var block_aabb := OaklandBlockSpec.get_block_aabb()
	_assert(block_aabb.size.x >= 120.0 and block_aabb.size.z >= 120.0, "Block AABB must span >= 120m x 120m")

	# 2. Verify pure headless shared collision shell (zero meshes, materials, lights, environments, cameras)
	var col_packed := load("res://scenes/world/oakland/oakland_block_collision.tscn") as PackedScene
	_assert(col_packed != null, "oakland_block_collision.tscn should load")
	var col_inst := col_packed.instantiate() as Node3D
	_assert(col_inst != null and col_inst.name == "OaklandBlockCollisionShell", "Collision root should be OaklandBlockCollisionShell")

	var bad_nodes: Array[String] = []
	_collect_bad_visual_nodes(col_inst, bad_nodes)
	_assert(bad_nodes.is_empty(), "Collision shell must contain zero visual/light/camera/env nodes (found: %s)" % [", ".join(bad_nodes)])

	for group_name: String in ["GroundAndStreets", "BuildingSolids", "PropsAndVehiclesCollision", "WorldBoundaryWalls"]:
		var body := col_inst.get_node_or_null(group_name) as StaticBody3D
		_assert(body != null, "Missing StaticBody3D collision group: %s" % group_name)
		if body != null:
			var shape_count := 0
			for child: Node in body.get_children():
				if child is CollisionShape3D and (child as CollisionShape3D).shape != null:
					shape_count += 1
			_assert(shape_count > 0, "Collision group %s must have valid CollisionShape3D children" % group_name)

	# Mount collision shell into SceneTree root and run real headless 3D physics raycasts
	root.add_child(col_inst)
	await physics_frame
	await physics_frame

	var space := root.get_world_3d().direct_space_state
	_assert(space != null, "PhysicsDirectSpaceState3D should be available in headless SceneTree")

	# Spawn clearance + road height (y = 0.0)
	var spawn_down := _ray(space, Vector3(0.0, 20.0, 0.0), Vector3(0.0, -5.0, 0.0))
	_assert(not spawn_down.is_empty(), "Downward ray at DefaultSpawn should hit roadway")
	if not spawn_down.is_empty():
		var hit_col := spawn_down["collider"] as Node
		var hit_pos: Vector3 = spawn_down["position"]
		_assert(hit_col != null and hit_col.name == "GroundAndStreets", "Spawn ground collider should be GroundAndStreets")
		_assert(absf(hit_pos.y - OaklandBlockSpec.ROAD_TOP_Y) < 0.02, "Spawn road Y should be ~0.0, got %.3f" % hit_pos.y)

	# 1929 GAME ST. (N-S) and Canal Alley (E-W) roadway checks
	for road_pt: Vector3 in [Vector3(0.0, 0.0, -35.0), Vector3(0.0, 0.0, 35.0), Vector3(-35.0, 0.0, 0.0), Vector3(35.0, 0.0, 0.0)]:
		var r_hit := _ray(space, road_pt + Vector3(0.0, 15.0, 0.0), road_pt + Vector3(0.0, -5.0, 0.0))
		_assert(not r_hit.is_empty() and absf((r_hit["position"] as Vector3).y - OaklandBlockSpec.ROAD_TOP_Y) < 0.02, "Roadway ray at %s should hit y=0.0" % [road_pt])

	# All 4 quadrant sidewalks (y = 0.18)
	for sw_pt: Vector3 in [Vector3(-9.0, 0.0, -9.0), Vector3(-9.0, 0.0, 9.0), Vector3(9.0, 0.0, -9.0), Vector3(9.0, 0.0, 9.0)]:
		var sw_hit := _ray(space, sw_pt + Vector3(0.0, 15.0, 0.0), sw_pt + Vector3(0.0, -5.0, 0.0))
		_assert(not sw_hit.is_empty() and absf((sw_hit["position"] as Vector3).y - OaklandBlockSpec.SIDEWALK_TOP_Y) < 0.02, "Sidewalk ray at %s should hit y=0.18" % [sw_pt])

	# Building solid roofs/walls checks
	var bank_hit := _ray(space, Vector3(-22.0, 25.0, -36.0), Vector3(-22.0, -1.0, -36.0))
	_assert(not bank_hit.is_empty() and (bank_hit["collider"] as Node).name == "BuildingSolids" and (bank_hit["position"] as Vector3).y > 10.0, "BankCornerBuilding_NW should have solid collider")

	var wall_hit := _ray(space, Vector3(-8.0, 1.5, -16.5), Vector3(-16.0, 1.5, -16.5))
	_assert(not wall_hit.is_empty() and (wall_hit["collider"] as Node).name == "BuildingSolids", "Horizontal ray toward HaberdasheryRow_NW should hit BuildingSolids")

	# Perimeter containment wall check on all 4 edges
	for b_ray: Array in [
		[Vector3(0.0, 1.5, -55.0), Vector3(0.0, 1.5, -65.0)],
		[Vector3(0.0, 1.5, 55.0), Vector3(0.0, 1.5, 65.0)],
		[Vector3(-55.0, 1.5, 0.0), Vector3(-65.0, 1.5, 0.0)],
		[Vector3(55.0, 1.5, 0.0), Vector3(65.0, 1.5, 0.0)]
	]:
		var bound_hit := _ray(space, b_ray[0], b_ray[1])
		_assert(not bound_hit.is_empty() and (bound_hit["collider"] as Node).name == "WorldBoundaryWalls", "Perimeter ray %s -> %s must hit WorldBoundaryWalls" % [b_ray[0], b_ray[1]])

	_free_node(col_inst)

	# 3. Verify all modular prefabs load cleanly
	for mod_path: String in [
		"res://scenes/world/oakland/modules/oakland_streetlight.tscn",
		"res://scenes/world/oakland/modules/oakland_street_sign.tscn",
		"res://scenes/world/oakland/modules/oakland_parked_sedan_black.tscn",
		"res://scenes/world/oakland/modules/oakland_parked_sedan_maroon.tscn",
		"res://scenes/world/oakland/modules/oakland_parked_sedan_navy.tscn",
		"res://scenes/world/oakland/modules/oakland_parked_sedan_olive.tscn",
		"res://scenes/world/oakland/modules/oakland_hydrant.tscn",
		"res://scenes/world/oakland/modules/oakland_bench.tscn",
		"res://scenes/world/oakland/modules/oakland_trash_bin.tscn",
		"res://scenes/world/oakland/modules/oakland_crate_cluster.tscn"
	]:
		var mod_scene := load(mod_path) as PackedScene
		_assert(mod_scene != null, "Modular prefab failed to load: %s" % mod_path)
		if mod_scene != null:
			var mi := mod_scene.instantiate()
			_assert(mi != null, "Modular prefab failed to instantiate: %s" % mod_path)
			_free_node(mi)

	# 4. Verify oakland_block.tscn (collision + spawn + NPC/mission/expansion sockets)
	var block_packed := load("res://scenes/world/oakland/oakland_block.tscn") as PackedScene
	_assert(block_packed != null, "oakland_block.tscn should load")
	var block_inst := block_packed.instantiate() as Node3D
	_assert(block_inst != null, "oakland_block.tscn should instantiate")
	_assert(block_inst.get_node_or_null("SharedCollision") != null, "oakland_block must instance SharedCollision")

	var spawn_marker := block_inst.get_node_or_null("DesignSocketsAndSpawns/DefaultSpawn") as Marker3D
	_assert(spawn_marker != null and spawn_marker.position.is_equal_approx(OaklandBlockSpec.DEFAULT_SPAWN_POS), "DefaultSpawn Marker3D must match OaklandBlockSpec.DEFAULT_SPAWN_POS")

	for marker_name: String in [
		"FutureNPC_DinerGreeter",
		"FutureNPC_ClubDoorman",
		"FutureNPC_ApothecaryClerk",
		"FutureNPC_CourtyardContact",
		"FutureMission_WarehouseDock",
		"ExpansionNorth",
		"ExpansionSouth",
		"ExpansionWest",
		"ExpansionEast"
	]:
		var mk := block_inst.get_node_or_null("DesignSocketsAndSpawns/%s" % marker_name) as Marker3D
		_assert(mk != null, "Missing block marker socket: %s" % marker_name)

	_free_node(block_inst)

	# 5. Verify oakland_world.tscn & offline oakland_dev_preview.tscn
	var world_packed := load("res://scenes/world/oakland/oakland_world.tscn") as PackedScene
	_assert(world_packed != null, "oakland_world.tscn should load")
	var world_inst := world_packed.instantiate() as Node3D
	_assert(world_inst != null, "oakland_world.tscn should instantiate")
	var we := world_inst.get_node_or_null("WorldEnvironment") as WorldEnvironment
	_assert(we != null and we.environment != null, "oakland_world must contain configured WorldEnvironment")
	var sun := world_inst.get_node_or_null("DuskKeyLight") as DirectionalLight3D
	_assert(sun != null and sun.shadow_enabled, "oakland_world must contain shadow-casting DuskKeyLight")
	_assert(world_inst.get_node_or_null("CityGridBlocks/Block_0_0") != null, "oakland_world must contain Block_0_0")
	_free_node(world_inst)

	var prev_packed := load("res://scenes/world/oakland/oakland_dev_preview.tscn") as PackedScene
	_assert(prev_packed != null, "oakland_dev_preview.tscn should load")
	var prev_inst := prev_packed.instantiate() as Node3D
	_assert(prev_inst != null, "oakland_dev_preview.tscn should instantiate")
	var cam := prev_inst.get_node_or_null("DevPreviewCamera") as OaklandDevPreviewCamera
	_assert(cam != null, "oakland_dev_preview must contain OaklandDevPreviewCamera")
	_assert(prev_inst.get_node_or_null("OaklandWorld") != null, "oakland_dev_preview must instance OaklandWorld")
	_free_node(prev_inst)

	# 6. Verify online-only main.tscn separation & clean project.godot (no M3 input mappings yet)
	var main_tscn_txt := FileAccess.get_file_as_string("res://scenes/boot/main.tscn")
	_assert(main_tscn_txt.find("oakland_dev_preview") == -1, "main.tscn must NEVER reference oakland_dev_preview.tscn")
	var client_app_txt := FileAccess.get_file_as_string("res://scripts/client/client_app.gd")
	_assert(client_app_txt.find("oakland_dev_preview") == -1, "client_app.gd must NEVER reference oakland_dev_preview.tscn")
	_assert(not InputMap.has_action("move_forward") and not InputMap.has_action("player_move_forward"), "Milestone 3 locomotion input actions must NOT be added to project.godot yet")

	await process_frame

	if _failures.is_empty():
		print("PASS: All Phase 3 Milestone 2 Oakland block checks passed!")
		quit(0)
	else:
		printerr("FAIL COUNT: %d" % _failures.size())
		quit(1)
