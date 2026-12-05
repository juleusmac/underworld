class_name OaklandRoadStreamer
extends RefCounted
## Pure 120m x 120m active block streaming coordinator shared by Server & Client.
## Determines the exact deduplicated set of populated blocks needed around all active
## players/cameras within `stream_radius_blocks`, returning minimal load/unload diffs.

var _network: OaklandRoadNetwork = null
var _stream_radius_blocks: int = 2
var _always_keep_block0: bool = true
var _active_blocks: Dictionary = {} # key "bx,bz" -> Vector2i
var _last_block_coords_signature: Dictionary = {} # focus deduplication cache


func _init(
	network: OaklandRoadNetwork = null,
	stream_radius_blocks: int = 2,
	always_keep_block0: bool = true
) -> void:
	_network = network if network != null else OaklandRoadNetwork.load_default()
	_stream_radius_blocks = maxi(0, stream_radius_blocks)
	_always_keep_block0 = always_keep_block0


func get_stream_radius_blocks() -> int:
	return _stream_radius_blocks


func get_active_block_coords() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for bc_var: Variant in _active_blocks.values():
		out.append(bc_var as Vector2i)
	return out


func get_active_block_count() -> int:
	return _active_blocks.size()


func is_block_active(block_coords: Vector2i) -> bool:
	return _active_blocks.has(OaklandRoadNetwork.block_key(block_coords))


func reset() -> void:
	_active_blocks.clear()
	_last_block_coords_signature.clear()


func update_active_positions(world_positions: Array[Vector3]) -> Dictionary:
	## Computes desired populated block set around all provided focus world positions
	## and returns `{changed, added: Array[Vector2i], removed: Array[Vector2i]}`.
	var focus_blocks := {}
	if _always_keep_block0:
		focus_blocks[OaklandRoadNetwork.block_key(Vector2i.ZERO)] = Vector2i.ZERO
	for pos: Vector3 in world_positions:
		var bc := OaklandGeoProjection.world_to_block_coords(pos)
		focus_blocks[OaklandRoadNetwork.block_key(bc)] = bc

	# Fast path: if the deduplicated set of actor focus block coords hasn't changed, skip scan!
	if focus_blocks.size() == _last_block_coords_signature.size() and not _active_blocks.is_empty():
		var same := true
		for fk: Variant in focus_blocks.keys():
			if not _last_block_coords_signature.has(fk):
				same = false
				break
		if same:
			return {"changed": false, "added": [], "removed": []}

	_last_block_coords_signature = focus_blocks.duplicate()

	var desired := {}
	for fb_var: Variant in focus_blocks.values():
		var center_bc: Vector2i = fb_var as Vector2i
		for dx: int in range(-_stream_radius_blocks, _stream_radius_blocks + 1):
			for dz: int in range(-_stream_radius_blocks, _stream_radius_blocks + 1):
				var cand := Vector2i(center_bc.x + dx, center_bc.y + dz)
				var k := OaklandRoadNetwork.block_key(cand)
				if not desired.has(k) and _network.has_block(cand):
					desired[k] = cand

	var added: Array[Vector2i] = []
	for k: Variant in desired.keys():
		if not _active_blocks.has(k):
			added.append(desired[k] as Vector2i)

	var removed: Array[Vector2i] = []
	for k: Variant in _active_blocks.keys():
		if not desired.has(k):
			removed.append(_active_blocks[k] as Vector2i)

	for r_bc: Vector2i in removed:
		_active_blocks.erase(OaklandRoadNetwork.block_key(r_bc))
	for a_bc: Vector2i in added:
		_active_blocks[OaklandRoadNetwork.block_key(a_bc)] = a_bc

	return {
		"changed": not added.is_empty() or not removed.is_empty(),
		"added": added,
		"removed": removed
	}
