class_name CitySpawnContract
extends RefCounted
## Typed character spawn and state handoff contract between Gateway and City simulation nodes.
## Preserves data-driven career keys (never invents undecided ranks) and strips DB credentials.

const DEFAULT_CITY_SPAWN_POSITIONS := {
	"oakland": Vector3(0.0, 0.5, 0.0),
	"chicago": Vector3(0.0, 0.5, 0.0)
}


static func get_default_spawn_position(city_id: String) -> Vector3:
	var clean_city := city_id.strip_edges()
	if DEFAULT_CITY_SPAWN_POSITIONS.has(clean_city):
		return DEFAULT_CITY_SPAWN_POSITIONS[clean_city]
	return Vector3(0.0, 0.5, 0.0)


static func build_spawn_handoff(
	character_snapshot: Dictionary,
	shard_id: String,
	city_id: String,
	lease_id: String
) -> Dictionary:
	var clean_shard := shard_id.strip_edges()
	var clean_city := city_id.strip_edges()
	var clean_lease := lease_id.strip_edges()

	if not WorldTopology.is_valid_shard_id(clean_shard):
		return {"ok": false, "code": "ERR_INVALID_SHARD", "error": "Invalid shard_id for spawn handoff."}
	if not WorldTopology.is_valid_city_id(clean_city):
		return {"ok": false, "code": "ERR_INVALID_CITY", "error": "Invalid city_id for spawn handoff."}
	if clean_lease.is_empty():
		return {"ok": false, "code": "ERR_INVALID_LEASE", "error": "Missing lease_id for spawn handoff."}

	var char_id := int(character_snapshot.get("id", 0))
	if char_id <= 0:
		return {"ok": false, "code": "ERR_CHARACTER_NOT_FOUND", "error": "Character snapshot missing valid id."}

	if String(character_snapshot.get("shard_id", "")) != clean_shard:
		return {"ok": false, "code": "ERR_SHARD_MISMATCH", "error": "Character snapshot shard_id mismatch."}
	if String(character_snapshot.get("current_city_id", "")) != clean_city:
		return {"ok": false, "code": "ERR_CITY_MISMATCH", "error": "Character snapshot current_city_id mismatch."}

	var city_states_var: Variant = character_snapshot.get("city_states", {})
	var city_states: Dictionary = city_states_var as Dictionary if typeof(city_states_var) == TYPE_DICTIONARY else {}
	var city_state_var: Variant = city_states.get(clean_city, {})
	var city_state: Dictionary = city_state_var as Dictionary if typeof(city_state_var) == TYPE_DICTIONARY else {}

	var default_pos := get_default_spawn_position(clean_city)
	var px := float(city_state.get("pos_x", default_pos.x))
	var py := float(city_state.get("pos_y", default_pos.y))
	var pz := float(city_state.get("pos_z", default_pos.z))
	# Newly created characters default to (0,0,0) in DB; lift to safe ground clearance if untouched.
	var updated_at := int(city_state.get("updated_at", 0))
	var created_at := int(character_snapshot.get("created_at", 0))
	if is_zero_approx(px) and is_zero_approx(py) and is_zero_approx(pz) and updated_at == created_at:
		px = default_pos.x
		py = default_pos.y
		pz = default_pos.z

	var handoff := {
		"character_id": char_id,
		"account_id": int(character_snapshot.get("account_id", 0)),
		"name": String(character_snapshot.get("name", "")),
		"shard_id": clean_shard,
		"city_id": clean_city,
		"lease_id": clean_lease,
		"spawn_x": px,
		"spawn_y": py,
		"spawn_z": pz,
		"cash_cents": int(character_snapshot.get("cash_cents", 0)),
		"bank_cents": int(character_snapshot.get("bank_cents", 0)),
		"heat_level": int(city_state.get("heat_level", 0)),
		"reputation_score": int(city_state.get("reputation_score", 0)),
		"career_id": String(character_snapshot.get("career_id", "")),
		"career_rank_key": String(character_snapshot.get("career_rank_key", "")),
		"influence_state_json": String(character_snapshot.get("influence_state_json", "{}")),
		"appearance_json": String(character_snapshot.get("appearance_json", "{}")),
		"city_data_json": String(city_state.get("city_data_json", "{}"))
	}
	return {"ok": true, "spawn": handoff}


static func validate_spawn_handoff(handoff: Dictionary) -> Dictionary:
	if int(handoff.get("character_id", 0)) <= 0:
		return {"ok": false, "code": "ERR_INVALID_SPAWN", "error": "Spawn handoff missing valid character_id."}
	if String(handoff.get("name", "")).strip_edges().is_empty():
		return {"ok": false, "code": "ERR_INVALID_SPAWN", "error": "Spawn handoff missing character name."}
	if String(handoff.get("lease_id", "")).strip_edges().is_empty():
		return {"ok": false, "code": "ERR_INVALID_SPAWN", "error": "Spawn handoff missing lease_id."}
	if not WorldTopology.is_valid_shard_id(String(handoff.get("shard_id", ""))):
		return {"ok": false, "code": "ERR_INVALID_SHARD", "error": "Spawn handoff has invalid shard_id."}
	if not WorldTopology.is_valid_city_id(String(handoff.get("city_id", ""))):
		return {"ok": false, "code": "ERR_INVALID_CITY", "error": "Spawn handoff has invalid city_id."}
	for k: String in ["spawn_x", "spawn_y", "spawn_z"]:
		if not handoff.has(k):
			return {"ok": false, "code": "ERR_INVALID_SPAWN", "error": "Spawn handoff missing '%s'." % k}
	return {"ok": true}


static func extract_spawn_vector(handoff: Dictionary) -> Vector3:
	return Vector3(
		float(handoff.get("spawn_x", 0.0)),
		float(handoff.get("spawn_y", 0.5)),
		float(handoff.get("spawn_z", 0.0))
	)


static func build_pose_checkpoint_patch(position: Vector3, extra_fields: Dictionary = {}) -> Dictionary:
	var patch := extra_fields.duplicate(true)
	patch["pos_x"] = position.x
	patch["pos_y"] = position.y
	patch["pos_z"] = position.z
	return patch
