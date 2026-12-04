extends SceneTree
## Verification test for Stage 3 Checkpoint 1: Typed City-to-Gateway interface & contracts.

var _failures: Array[String] = []


class MockGatewayTransport extends GatewayClientInterface:
	var last_request: Dictionary = {}
	var response_mode: String = "ok"

	func _dispatch(request: Dictionary) -> Dictionary:
		last_request = request.duplicate(true)
		if response_mode == "missing_version":
			return {"unexpected": true}
		if response_mode == "missing_fields":
			return {
				"protocol_version": GatewayProtocol.PROTOCOL_VERSION,
				"request_id": String(request["request_id"]),
				"message_type": String(request["message_type"])
			}
		return GatewayProtocol.make_response(
			String(request["request_id"]),
			String(request["message_type"]),
			true,
			{"echo_message": String(request["message_type"])}
		)


func _init() -> void:
	call_deferred("_run")


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)
		printerr("FAIL: %s" % msg)


func _run() -> void:
	print("=== Stage 3 Checkpoint 1: Typed Gateway Protocol & Contracts Test ===")

	# 1. Request / Response envelope construction and JSON round-trip.
	var reg_payload := GatewayProtocol.build_register_city_payload("shard_01", "oakland", "127.0.0.1", 7011, 100, "oak_s1")
	var req := GatewayProtocol.make_request(GatewayProtocol.MSG_REGISTER_CITY, reg_payload, "shard_01", "oakland", "req_test_1", 1796400100)
	_assert(GatewayProtocol.validate_request_envelope(req).get("ok", false), "Valid register_city_node request must pass validation.")

	var wire_bytes := GatewayProtocol.encode_json(req)
	var decoded := GatewayProtocol.decode_json(wire_bytes)
	_assert(decoded.get("ok", false), "JSON decode failed: %s" % decoded.get("error", ""))
	var decoded_env: Dictionary = decoded["envelope"]
	_assert(GatewayProtocol.validate_request_envelope(decoded_env).get("ok", false), "Decoded request envelope must remain valid.")
	_assert(String(decoded_env["payload"]["city_id"]) == "oakland", "Decoded city_id mismatch.")

	# 2. Envelope & payload guardrails (version mismatch, unknown message, invalid shard/city, cap > 100, same-city transfer).
	var bad_ver := req.duplicate(true)
	bad_ver["protocol_version"] = 99
	_assert(not GatewayProtocol.validate_request_envelope(bad_ver).get("ok", true), "Wrong protocol_version must fail.")

	var bad_msg := GatewayProtocol.make_request("invented_rpc", {}, "shard_01", "oakland")
	_assert(not GatewayProtocol.validate_request_envelope(bad_msg).get("ok", true), "Unknown message_type must fail.")

	var bad_shard := GatewayProtocol.make_request(
		GatewayProtocol.MSG_REGISTER_CITY,
		GatewayProtocol.build_register_city_payload("oakland_only", "oakland", "127.0.0.1", 7011, 100),
		"oakland_only",
		"oakland"
	)
	_assert(not GatewayProtocol.validate_request_envelope(bad_shard).get("ok", true), "Non-official shard must be rejected.")

	var bad_cap := GatewayProtocol.make_request(
		GatewayProtocol.MSG_REGISTER_CITY,
		GatewayProtocol.build_register_city_payload("shard_01", "oakland", "127.0.0.1", 7011, 250),
		"shard_01",
		"oakland"
	)
	_assert(not GatewayProtocol.validate_request_envelope(bad_cap).get("ok", true), "Cap > 100 must be rejected.")

	var same_city_xfer := GatewayProtocol.make_request(
		GatewayProtocol.MSG_BEGIN_CITY_TRANSFER,
		GatewayProtocol.build_city_transfer_payload(1, "lease_abc", "oakland", "oakland"),
		"shard_01",
		"oakland"
	)
	_assert(not GatewayProtocol.validate_request_envelope(same_city_xfer).get("ok", true), "Same-city transfer must be rejected.")

	var valid_xfer := GatewayProtocol.make_request(
		GatewayProtocol.MSG_BEGIN_CITY_TRANSFER,
		GatewayProtocol.build_city_transfer_payload(1, "lease_abc", "oakland", "chicago", {"pos_x": 10.0}),
		"shard_01",
		"oakland"
	)
	_assert(GatewayProtocol.validate_request_envelope(valid_xfer).get("ok", false), "Oakland->Chicago transfer request must validate cleanly.")

	# 3. Typed interface validation before dispatch + malformed response rejection.
	var mock := MockGatewayTransport.new()
	var ping_res := mock.health_ping()
	_assert(ping_res.get("ok", false) and String(ping_res["data"]["echo_message"]) == GatewayProtocol.MSG_HEALTH_PING, "health_ping interface failed.")

	var bad_commit_res := mock.commit_character_state("shard_01", "oakland", 0, "lease_1", {"pos_x": 1.0})
	_assert(not bad_commit_res.get("ok", true), "Interface must reject character_id <= 0 before dispatching.")

	var ok_commit_res := mock.commit_character_state("shard_01", "oakland", 7, "lease_1", CitySpawnContract.build_pose_checkpoint_patch(Vector3(3.0, 0.5, -2.0)), "cp_req_1")
	_assert(ok_commit_res.get("ok", false), "Valid commit_character_state failed.")
	_assert(String(mock.last_request["request_id"]) == "cp_req_1", "Request ID propagation failed.")

	mock.response_mode = "missing_version"
	var missing_ver_res := mock.health_ping()
	_assert(not missing_ver_res.get("ok", true) and String(missing_ver_res["code"]) == "ERR_PROTOCOL_VERSION", "Missing response version must return ERR_PROTOCOL_VERSION.")

	mock.response_mode = "missing_fields"
	var malformed_res := mock.health_ping()
	_assert(not malformed_res.get("ok", true) and String(malformed_res["code"]) == "ERR_INVALID_RESPONSE", "Malformed Gateway response missing ok/data must return ERR_INVALID_RESPONSE.")
	mock.response_mode = "ok"

	# 4. CitySpawnContract tests for Oakland spawn handoff & design preservation.
	var fresh_snapshot := {
		"id": 12,
		"account_id": 4,
		"name": "SouthSideEd",
		"shard_id": "shard_01",
		"current_city_id": "oakland",
		"cash_cents": 15000,
		"bank_cents": 5000,
		"career_id": "",
		"career_rank_key": "",
		"influence_state_json": "{}",
		"appearance_json": "{\"coat\":\"trench\"}",
		"created_at": 1000,
		"updated_at": 1000,
		"city_states": {
			"oakland": {
				"city_id": "oakland",
				"heat_level": 0,
				"reputation_score": 0,
				"pos_x": 0.0,
				"pos_y": 0.0,
				"pos_z": 0.0,
				"city_data_json": "{}",
				"updated_at": 1000
			},
			"chicago": {
				"city_id": "chicago",
				"heat_level": 0,
				"reputation_score": 0,
				"pos_x": 0.0,
				"pos_y": 0.0,
				"pos_z": 0.0,
				"city_data_json": "{}",
				"updated_at": 1000
			}
		}
	}
	var spawn_res := CitySpawnContract.build_spawn_handoff(fresh_snapshot, "shard_01", "oakland", "lease_xyz")
	_assert(spawn_res.get("ok", false), "Oakland spawn handoff failed: %s" % spawn_res.get("error", ""))
	var handoff: Dictionary = spawn_res["spawn"]
	_assert(CitySpawnContract.validate_spawn_handoff(handoff).get("ok", false), "Spawn handoff validation failed.")
	_assert(is_equal_approx(CitySpawnContract.extract_spawn_vector(handoff).y, 0.5), "Fresh character should spawn at safe ground height y=0.5.")
	_assert(String(handoff["career_id"]) == "" and String(handoff["career_rank_key"]) == "", "Undecided career fields must stay empty.")
	_assert(not handoff.has("password_hash") and not handoff.has("password_salt"), "Spawn handoff must never include account credentials.")

	var mismatch_spawn := CitySpawnContract.build_spawn_handoff(fresh_snapshot, "shard_02", "oakland", "lease_xyz")
	_assert(not mismatch_spawn.get("ok", true), "Shard mismatch on spawn handoff must fail.")

	if _failures.is_empty():
		print("STAGE 3 CHECKPOINT 1 PROTOCOL & CONTRACTS TEST PASSED.")
		quit(0)
	else:
		printerr("STAGE 3 CHECKPOINT 1 PROTOCOL & CONTRACTS TEST FAILED (%d failures)." % _failures.size())
		quit(1)
