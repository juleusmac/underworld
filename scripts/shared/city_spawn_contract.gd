class_name CitySpawnContract
extends RefCounted
## Typed character spawn and state handoff contract between Gateway and City simulation nodes.
## Preserves data-driven career keys (never invents undecided ranks) and strips DB credentials.

const CONTRACT_VERSION := 1

const DEFAULT_CITY_SPAWN_POSITIONS := {
	"oakland": Vector3(0.0, 0.5, 0.0),
	"chicago": Vector3(0.0, 0.5, 0.0)
}


static func get_default_spawn_position(city_id: String) -> Vector3:
	var clean_city := city_id.strip_edges()
	if DEFAULT_CITY_SPAWN_POSITIONS.has(clean_city):
		return DEFAULT_CITY_SPAWN_POSITIONS[clean_city]
	return Vector3(0.0, 0.5, 0.0)


static func _validate_json_dict_string(raw_json: Variant, field_name: String) -> Dictionary:
	if typeof(raw_json) != TYPE_STRING:
		return {"ok": false, "code": "ERR_MALFORMED_CHARACTER_STATE", "error": "Field '%s' must be a JSON String." % field_name}
	var text := String(raw_json)
	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		return {"ok": false, "code": "ERR_MALFORMED_CHARACTER_STATE", "error": "Field '%s' must parse to a JSON object." % field_name}
	return {"ok": true}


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

	var account_id := int(character_snapshot.get("account_id", 0))
	if account_id <= 0:
		return {"ok": false, "code": "ERR_MALFORMED_CHARACTER_STATE", "error": "Character snapshot missing valid account_id."}

	var char_name := String(character_snapshot.get("name", "")).strip_edges()
	if char_name.is_empty():
		return {"ok": false, "code": "ERR_MALFORMED_CHARACTER_STATE", "error": "Character snapshot missing character name."}

	if String(character_snapshot.get("shard_id", "")) != clean_shard:
		return {"ok": false, "code": "ERR_SHARD_MISMATCH", "error": "Character snapshot shard_id mismatch."}
	if String(character_snapshot.get("current_city_id", "")) != clean_city:
		return {"ok": false, "code": "ERR_CITY_MISMATCH", "error": "Character snapshot current_city_id mismatch."}

	var city_states_var: Variant = character_snapshot.get("city_states", null)
	if typeof(city_states_var) != TYPE_DICTIONARY:
		return {"ok": false, "code": "ERR_MALFORMED_CHARACTER_STATE", "error": "Character snapshot missing city_states dictionary."}
	var city_states: Dictionary = city_states_var as Dictionary
	if not city_states.has(clean_city) or typeof(city_states[clean_city]) != TYPE_DICTIONARY:
		return {"ok": false, "code": "ERR_MALFORMED_CHARACTER_STATE", "error": "Character snapshot missing city_state for '%s'." % clean_city}
	var city_state: Dictionary = city_states[clean_city] as Dictionary

	var cash_cents := int(character_snapshot.get("cash_cents", -1))
	var bank_cents := int(character_snapshot.get("bank_cents", -1))
	var heat_level := int(city_state.get("heat_level", -1))
	if cash_cents < 0 or bank_cents < 0 or heat_level < 0:
		return {"ok": false, "code": "ERR_MALFORMED_CHARACTER_STATE", "error": "Negative balance or heat in character snapshot."}

	var inf_json: Variant = character_snapshot.get("influence_state_json", "{}")
	var app_json: Variant = character_snapshot.get("appearance_json", "{}")
	var city_json: Variant = city_state.get("city_data_json", "{}")
	for pair: Array in [
		[inf_json, "influence_state_json"],
		[app_json, "appearance_json"],
		[city_json, "city_data_json"]
	]:
		var jcheck := _validate_json_dict_string(pair[0], String(pair[1]))
		if not jcheck.get("ok", false):
			return jcheck

	if not city_state.has("pos_x") or not city_state.has("pos_y") or not city_state.has("pos_z"):
		return {"ok": false, "code": "ERR_MALFORMED_CHARACTER_STATE", "error": "City state missing position coordinates."}

	var default_pos := get_default_spawn_position(clean_city)
	var px := float(city_state["pos_x"])
	var py := float(city_state["pos_y"])
	var pz := float(city_state["pos_z"])
	for coord: float in [px, py, pz]:
		if is_nan(coord) or is_inf(coord):
			return {"ok": false, "code": "ERR_MALFORMED_CHARACTER_STATE", "error": "Non-finite spawn coordinates."}

	# Newly created characters default to (0,0,0) in DB; lift to safe ground clearance if untouched.
	var updated_at := int(city_state.get("updated_at", 0))
	var created_at := int(character_snapshot.get("created_at", 0))
	if is_zero_approx(px) and is_zero_approx(py) and is_zero_approx(pz) and updated_at == created_at:
		px = default_pos.x
		py = default_pos.y
		pz = default_pos.z

	var handoff := {
		"contract_version": CONTRACT_VERSION,
		"character_id": char_id,
		"account_id": account_id,
		"name": char_name,
		"shard_id": clean_shard,
		"city_id": clean_city,
		"lease_id": clean_lease,
		"spawn_x": px,
		"spawn_y": py,
		"spawn_z": pz,
		"cash_cents": cash_cents,
		"bank_cents": bank_cents,
		"heat_level": heat_level,
		"reputation_score": int(city_state.get("reputation_score", 0)),
		"career_id": String(character_snapshot.get("career_id", "")),
		"career_rank_key": String(character_snapshot.get("career_rank_key", "")),
		"influence_state_json": String(inf_json),
		"appearance_json": String(app_json),
		"city_data_json": String(city_json)
	}
	return {"ok": true, "spawn": handoff}


static func validate_spawn_handoff(handoff: Dictionary) -> Dictionary:
	if int(handoff.get("contract_version", 0)) != CONTRACT_VERSION:
		return {"ok": false, "code": "ERR_INVALID_SPAWN", "error": "Spawn handoff has unsupported contract_version."}
	if int(handoff.get("account_id", 0)) <= 0:
		return {"ok": false, "code": "ERR_INVALID_SPAWN", "error": "Spawn handoff missing valid account_id."}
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
	if int(handoff.get("cash_cents", -1)) < 0 or int(handoff.get("bank_cents", -1)) < 0 or int(handoff.get("heat_level", -1)) < 0:
		return {"ok": false, "code": "ERR_INVALID_SPAWN", "error": "Spawn handoff contains negative authoritative counters."}
	for k: String in ["spawn_x", "spawn_y", "spawn_z"]:
		if not handoff.has(k):
			return {"ok": false, "code": "ERR_INVALID_SPAWN", "error": "Spawn handoff missing '%s'." % k}
		var v := float(handoff[k])
		if is_nan(v) or is_inf(v):
			return {"ok": false, "code": "ERR_INVALID_SPAWN", "error": "Spawn handoff coordinate '%s' is non-finite." % k}
	return {"ok": true}


static func to_structured_handoff(handoff: Dictionary, lease_expires_at: int = 0) -> Dictionary:
	return {
		"contract_version": int(handoff.get("contract_version", CONTRACT_VERSION)),
		"account_identity": {
			"account_id": int(handoff.get("account_id", 0))
		},
		"character_identity": {
			"character_id": int(handoff.get("character_id", 0)),
			"name": String(handoff.get("name", ""))
		},
		"location": {
			"shard_id": String(handoff.get("shard_id", "")),
			"city_id": String(handoff.get("city_id", "")),
			"spawn_position": {
				"x": float(handoff.get("spawn_x", 0.0)),
				"y": float(handoff.get("spawn_y", 0.5)),
				"z": float(handoff.get("spawn_z", 0.0))
			}
		},
		"character_state": {
			"cash_cents": int(handoff.get("cash_cents", 0)),
			"bank_cents": int(handoff.get("bank_cents", 0)),
			"heat_level": int(handoff.get("heat_level", 0)),
			"reputation_score": int(handoff.get("reputation_score", 0)),
			"career_id": String(handoff.get("career_id", "")),
			"career_rank_key": String(handoff.get("career_rank_key", "")),
			"influence_state_json": String(handoff.get("influence_state_json", "{}")),
			"appearance_json": String(handoff.get("appearance_json", "{}")),
			"city_data_json": String(handoff.get("city_data_json", "{}"))
		},
		"session": {
			"lease_id": String(handoff.get("lease_id", "")),
			"expires_at": lease_expires_at
		}
	}


static func to_client_spawn_payload(handoff: Dictionary, lease_expires_at: int = 0) -> Dictionary:
	## Client-safe view: omits lease_id, account_id, bearer tokens, DB internals, and internal secrets.
	var structured := to_structured_handoff(handoff, lease_expires_at)
	return {
		"contract_version": int(structured["contract_version"]),
		"identity": structured["character_identity"].duplicate(true),
		"location": structured["location"].duplicate(true),
		"character_state": structured["character_state"].duplicate(true),
		"session": {
			"session_active": true,
			"expires_at": lease_expires_at
		}
	}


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
