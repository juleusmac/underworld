class_name OaklandRoadCollisionBuilder
extends RefCounted
## Pure headless M2 physics collision chunk generator for 120m x 120m Oakland blocks.
## Strictly contains ZERO VisualInstance3D, Light3D, Camera3D, Materials, or UI nodes.
##
## Block (0, 0) reuses the verified Phase 3 oakland_block_collision.tscn interior
## (including ApothecaryCorner_NE, sidewalks, 1929 GAME ST., Canal Alley) while
## suppressing outer WorldBoundaryWalls so N/S/W/E seams connect seamlessly into Downtown.

const BLOCK0_COLLISION_SCENE := "res://scenes/world/oakland/oakland_block_collision.tscn"

var _network: OaklandRoadNetwork = null
var _world_map: OaklandWorldMap = null
var _chunk_shape_cache: Dictionary = {} # key "bx,bz" -> Array of {body_group, transform, shape}


func _init(network: OaklandRoadNetwork = null, world_map: OaklandWorldMap = null) -> void:
	_network = network if network != null else OaklandRoadNetwork.load_default()
	_world_map = world_map if world_map != null else OaklandWorldMap.load_default()


func build_block_collision_node(block_coords: Vector2i, connected_m2_mode: bool = true) -> Node3D:
	if block_coords == Vector2i.ZERO:
		return _build_prototype_block0_collision(connected_m2_mode)

	var key := OaklandRoadNetwork.block_key(block_coords)
	var specs := _get_or_build_chunk_specs(block_coords, key)

	var root := Node3D.new()
	root.name = "BlockCollision_%d_%d" % [block_coords.x, block_coords.y]

	var ground_body := StaticBody3D.new()
	ground_body.name = "GroundAndStreets"
	var sidewalk_body := StaticBody3D.new()
	sidewalk_body.name = "Sidewalks"
	var deck_body := StaticBody3D.new()
	deck_body.name = "FreewayDecks"
	var barrier_body := StaticBody3D.new()
	barrier_body.name = "RoadBarriersAndWalls"

	root.add_child(ground_body)
	root.add_child(sidewalk_body)
	root.add_child(deck_body)
	root.add_child(barrier_body)

	var bodies := {
		"GroundAndStreets": ground_body,
		"Sidewalks": sidewalk_body,
		"FreewayDecks": deck_body,
		"RoadBarriersAndWalls": barrier_body
	}

	var idx := 0
	for spec_var: Variant in specs:
		var spec: Dictionary = spec_var as Dictionary
		var cs := CollisionShape3D.new()
		cs.name = "Shape_%d" % idx
		cs.shape = spec["shape"] as Shape3D
		cs.transform = spec["transform"] as Transform3D
		(bodies[String(spec["body"])] as StaticBody3D).add_child(cs)
		idx += 1

	return root


func _build_prototype_block0_collision(connected_m2_mode: bool) -> Node3D:
	var packed := load(BLOCK0_COLLISION_SCENE) as PackedScene
	if packed == null:
		var empty := Node3D.new()
		empty.name = "BlockCollision_0_0_Missing"
		return empty
	var inst := packed.instantiate() as Node3D
	inst.name = "BlockCollision_0_0"
	if connected_m2_mode:
		# Open N/S/W/E street expansion portals while retaining all Block_0_0 buildings & interior props
		var walls := inst.get_node_or_null("WorldBoundaryWalls")
		if walls != null:
			inst.remove_child(walls)
			walls.free()
	return inst


func _get_or_build_chunk_specs(block_coords: Vector2i, key: String) -> Array:
	if _chunk_shape_cache.has(key):
		return _chunk_shape_cache[key] as Array

	var specs: Array = []
	var man := _network.get_block_manifest(block_coords)
	var center := OaklandGeoProjection.block_coords_to_world_center(block_coords)
	var touches_water := _network.is_block_touching_water(block_coords, _world_map)

	if not touches_water:
		# Continuous dry-land / road foundation slab across 120m x 120m (top at y = 0.0)
		var ground_box := BoxShape3D.new()
		ground_box.size = Vector3(OaklandBlockSpec.BLOCK_WIDTH_M, 1.0, OaklandBlockSpec.BLOCK_DEPTH_M)
		specs.append({
			"body": "GroundAndStreets",
			"shape": ground_box,
			"transform": Transform3D(Basis.IDENTITY, Vector3(center.x, -0.5, center.z))
		})
	else:
		# Water-adjacent blocks: exact road/apron/crosswalk slabs + shallow basin floor (-2.4m)
		var basin_box := BoxShape3D.new()
		basin_box.size = Vector3(OaklandBlockSpec.BLOCK_WIDTH_M, 1.0, OaklandBlockSpec.BLOCK_DEPTH_M)
		specs.append({
			"body": "GroundAndStreets",
			"shape": basin_box,
			"transform": Transform3D(Basis.IDENTITY, Vector3(center.x, -2.9, center.z))
		})
		for rs_var: Variant in (man.get("road_surfaces", []) as Array):
			var rs: Dictionary = rs_var as Dictionary
			_append_prism_spec(specs, "GroundAndStreets", rs.get("polygon_xz", []) as Array, float(rs.get("y", 0.0)) - 1.0, float(rs.get("y", 0.0)))
		for ap_var: Variant in (man.get("aprons", []) as Array):
			var ap: Dictionary = ap_var as Dictionary
			_append_prism_spec(specs, "GroundAndStreets", ap.get("polygon_xz", []) as Array, float(ap.get("y", 0.0)) - 1.0, float(ap.get("y", 0.0)))

	# Raised concrete sidewalks (top at y = 0.18m so PlayerKinematics climbs cleanly)
	for sw_var: Variant in (man.get("sidewalk_surfaces", []) as Array):
		var sw: Dictionary = sw_var as Dictionary
		_append_prism_spec(specs, "Sidewalks", sw.get("polygon_xz", []) as Array, -0.1, float(sw.get("top_y", OaklandBlockSpec.SIDEWALK_TOP_Y)))

	# Elevated highway viaduct decks
	for vd_var: Variant in (man.get("viaduct_decks", []) as Array):
		var vd: Dictionary = vd_var as Dictionary
		var top_y := float(vd.get("deck_top_y", 6.0))
		var thick := float(vd.get("deck_thickness_m", 1.2))
		_append_prism_spec(specs, "FreewayDecks", vd.get("polygon_xz", []) as Array, top_y - thick, top_y)

	# Freeway concrete Jersey barriers
	for vb_var: Variant in (man.get("viaduct_barriers", []) as Array):
		var vb: Dictionary = vb_var as Dictionary
		_append_prism_spec(specs, "RoadBarriersAndWalls", vb.get("polygon_xz", []) as Array, float(vb.get("bottom_y", 6.0)), float(vb.get("top_y", 7.15)))

	# Sloped freeway on/off-ramp prisms
	for rm_var: Variant in (man.get("ramp_surfaces", []) as Array):
		var rm: Dictionary = rm_var as Dictionary
		var s_arr: Array = rm.get("start_xz", [0.0, 0.0]) as Array
		var e_arr: Array = rm.get("end_xz", [0.0, 0.0]) as Array
		var pts := OaklandRoadGeometryMath.make_sloped_ramp_prism_points(
			rm.get("polygon_xz", []) as Array,
			Vector2(float(s_arr[0]), float(s_arr[1])),
			Vector2(float(e_arr[0]), float(e_arr[1])),
			float(rm.get("start_y", 0.0)),
			float(rm.get("end_y", 0.0)),
			0.8
		)
		if pts.size() >= 6:
			var conv := ConvexPolygonShape3D.new()
			conv.points = pts
			specs.append({
				"body": "FreewayDecks",
				"shape": conv,
				"transform": Transform3D.IDENTITY
			})

	_chunk_shape_cache[key] = specs
	return specs


func _append_prism_spec(specs: Array, body_name: String, poly_xz: Array, y_bottom: float, y_top: float) -> void:
	var pts := OaklandRoadGeometryMath.make_convex_prism_points(poly_xz, y_bottom, y_top)
	if pts.size() < 6:
		return
	var shape := ConvexPolygonShape3D.new()
	shape.points = pts
	specs.append({
		"body": body_name,
		"shape": shape,
		"transform": Transform3D.IDENTITY
	})


func get_cached_chunk_count() -> int:
	return _chunk_shape_cache.size()
