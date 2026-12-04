class_name WorldTopology
extends RefCounted
## Authoritative launch shard and dual-city definitions.
## Both Oakland and Chicago exist inside every official shard.

const LAUNCH_OFFICIAL_SHARDS: Array[String] = ["shard_01", "shard_02"]
const CITIES_PER_SHARD: Array[String] = ["oakland", "chicago"]
const DEFAULT_SHARD_PLAYER_CAP := 100
const DEFAULT_STARTING_CITY := "oakland"


static func is_valid_shard_id(shard_id: String, allowed_shards: Array[String] = LAUNCH_OFFICIAL_SHARDS) -> bool:
	var normalized := shard_id.strip_edges()
	return normalized in allowed_shards


static func is_valid_city_id(city_id: String) -> bool:
	return city_id.strip_edges() in CITIES_PER_SHARD
