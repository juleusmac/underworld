class_name OaklandBlockSpec
extends RefCounted
## Pure shared specification for the first 120m x 120m Oakland city block.
## Zero rendering, shader, UI, or SQLite dependencies — safe for both headless server & client.

const BLOCK_WIDTH_M := 120.0
const BLOCK_DEPTH_M := 120.0
const BLOCK_HALF_EXTENT_M := 60.0

const ROAD_TOP_Y := 0.0
const SIDEWALK_TOP_Y := 0.18
const CENTER_STREET_HALF_W := 6.0 # 1929 GAME ST. (12m roadway)
const ALLEY_HALF_W := 4.0 # Canal Cross-Alley (8m corridor)
const OUTER_ROAD_INNER_ABS := 53.0 # Outer perimeter half-streets: 53m..60m

const DEFAULT_SPAWN_POS := Vector3(0.0, 0.5, 0.0)
const PLAYER_WORLD_BOUNDS_MIN := Vector3(-59.5, -1.0, -59.5)
const PLAYER_WORLD_BOUNDS_MAX := Vector3(59.5, 32.0, 59.5)


static func get_block_aabb() -> AABB:
	return AABB(
		Vector3(-BLOCK_HALF_EXTENT_M, -1.0, -BLOCK_HALF_EXTENT_M),
		Vector3(BLOCK_WIDTH_M, 36.0, BLOCK_DEPTH_M)
	)


static func is_position_within_block(pos: Vector3) -> bool:
	return (
		pos.x >= PLAYER_WORLD_BOUNDS_MIN.x
		and pos.x <= PLAYER_WORLD_BOUNDS_MAX.x
		and pos.z >= PLAYER_WORLD_BOUNDS_MIN.z
		and pos.z <= PLAYER_WORLD_BOUNDS_MAX.z
		and pos.y >= PLAYER_WORLD_BOUNDS_MIN.y
		and pos.y <= PLAYER_WORLD_BOUNDS_MAX.y
	)
