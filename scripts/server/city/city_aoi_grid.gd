class_name CityAoiGrid
extends RefCounted
## Spatial hash grid for per-client Area of Interest (AOI) filtering with enter/exit hysteresis.
## Ensures O(local density) neighbor queries and strict distance-sorted replication budgets.

var cell_size_m: float = SimProtocol.AOI_CELL_SIZE_M
var enter_radius_m: float = SimProtocol.AOI_ENTER_RADIUS_M
var exit_radius_m: float = SimProtocol.AOI_EXIT_RADIUS_M
var max_neighbors: int = SimProtocol.MAX_VISIBLE_REPLICATED_PLAYERS

var _positions: Dictionary = {} # entity_id (int) -> Vector3
var _cells: Dictionary = {} # Vector2i -> Array[int]


func _cell_for(pos: Vector3) -> Vector2i:
	return Vector2i(int(floor(pos.x / cell_size_m)), int(floor(pos.z / cell_size_m)))


func clear() -> void:
	_positions.clear()
	_cells.clear()


func rebuild(entities_pos: Dictionary) -> void:
	clear()
	for eid_var: Variant in entities_pos.keys():
		var eid := int(eid_var)
		var pos: Vector3 = entities_pos[eid_var]
		_positions[eid] = pos
		var key := _cell_for(pos)
		if not _cells.has(key):
			_cells[key] = []
		(_cells[key] as Array).append(eid)


func compute_visible_for_viewer(viewer_id: int, prev_aoi_set: Dictionary) -> Dictionary:
	if not _positions.has(viewer_id):
		return {"visible": [], "added": [], "removed": [], "next_set": {}}

	var viewer_pos: Vector3 = _positions[viewer_id]
	var center_cell := _cell_for(viewer_pos)
	var cell_span := int(ceil(exit_radius_m / cell_size_m))
	var enter_sq := enter_radius_m * enter_radius_m
	var exit_sq := exit_radius_m * exit_radius_m

	var candidates: Array[Dictionary] = []
	for dx: int in range(-cell_span, cell_span + 1):
		for dz: int in range(-cell_span, cell_span + 1):
			var c_key := Vector2i(center_cell.x + dx, center_cell.y + dz)
			if not _cells.has(c_key):
				continue
			var bucket: Array = _cells[c_key]
			for eid_var: Variant in bucket:
				var eid := int(eid_var)
				if eid == viewer_id:
					continue
				var pos: Vector3 = _positions[eid]
				var d2 := Vector2(pos.x - viewer_pos.x, pos.z - viewer_pos.z).length_squared()
				var threshold := exit_sq if prev_aoi_set.has(eid) else enter_sq
				if d2 <= threshold:
					candidates.append({"entity_id": eid, "dist_sq": d2})

	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var da := float(a["dist_sq"])
		var db := float(b["dist_sq"])
		if is_equal_approx(da, db):
			return int(a["entity_id"]) < int(b["entity_id"])
		return da < db
	)

	var kept_ids: Array[int] = []
	var next_set: Dictionary = {}
	var limit := mini(candidates.size(), max_neighbors)
	for i: int in range(limit):
		var eid := int(candidates[i]["entity_id"])
		kept_ids.append(eid)
		next_set[eid] = true

	var added: Array[int] = []
	for eid: int in kept_ids:
		if not prev_aoi_set.has(eid):
			added.append(eid)

	var removed: Array[int] = []
	for old_var: Variant in prev_aoi_set.keys():
		var old_id := int(old_var)
		if not next_set.has(old_id):
			removed.append(old_id)

	return {
		"visible": kept_ids,
		"added": added,
		"removed": removed,
		"next_set": next_set
	}
