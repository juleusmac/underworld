class_name GatewayProtocol
extends RefCounted
## Versioned, typed message contracts for Client <-> Gateway and City <-> Gateway communication.
## Pure shared module: zero SQLite, UI, or rendering dependencies.

const PROTOCOL_VERSION := 1

# Gateway & City node lifecycle messages
const MSG_HEALTH_PING := "health_ping"
const MSG_REGISTER_CITY := "register_city_node"
const MSG_HEARTBEAT_CITY := "heartbeat_city_node"
const MSG_UNREGISTER_CITY := "unregister_city_node"

# Client-to-Gateway pre-spawn auth & character lobby messages
const MSG_AUTH_REGISTER := "auth_register"
const MSG_AUTH_LOGIN := "auth_login"
const MSG_AUTH_LOGOUT := "auth_logout"
const MSG_LIST_SHARDS := "list_shards"
const MSG_LIST_CHARACTERS := "list_characters"
const MSG_CREATE_CHARACTER := "create_character"
const MSG_REQUEST_JOIN_TICKET := "request_join_ticket"

# City-to-Gateway authoritative session & persistence messages
const MSG_CLAIM_JOIN_TICKET := "claim_join_ticket"
const MSG_RENEW_LEASE := "renew_session_lease"
const MSG_COMMIT_STATE := "commit_character_state"
const MSG_BEGIN_CITY_TRANSFER := "begin_city_transfer"
const MSG_ABORT_CITY_TRANSFER := "abort_city_transfer"
const MSG_RECOVER_TRANSFER := "recover_city_transfer"
const MSG_RELEASE_LEASE := "release_session_lease"

const ALL_MESSAGE_TYPES: Array[String] = [
	MSG_HEALTH_PING,
	MSG_REGISTER_CITY,
	MSG_HEARTBEAT_CITY,
	MSG_UNREGISTER_CITY,
	MSG_AUTH_REGISTER,
	MSG_AUTH_LOGIN,
	MSG_AUTH_LOGOUT,
	MSG_LIST_SHARDS,
	MSG_LIST_CHARACTERS,
	MSG_CREATE_CHARACTER,
	MSG_REQUEST_JOIN_TICKET,
	MSG_CLAIM_JOIN_TICKET,
	MSG_RENEW_LEASE,
	MSG_COMMIT_STATE,
	MSG_BEGIN_CITY_TRANSFER,
	MSG_ABORT_CITY_TRANSFER,
	MSG_RECOVER_TRANSFER,
	MSG_RELEASE_LEASE
]

const CITY_SCOPED_MESSAGES: Array[String] = [
	MSG_REGISTER_CITY,
	MSG_HEARTBEAT_CITY,
	MSG_UNREGISTER_CITY,
	MSG_CLAIM_JOIN_TICKET,
	MSG_RENEW_LEASE,
	MSG_COMMIT_STATE,
	MSG_BEGIN_CITY_TRANSFER,
	MSG_ABORT_CITY_TRANSFER,
	MSG_RELEASE_LEASE
]

const FORBIDDEN_CLIENT_STATE_KEYS: Array[String] = [
	"account_id",
	"cash_cents",
	"bank_cents",
	"career_id",
	"career_rank_key",
	"heat_level",
	"reputation_score",
	"influence_state_json",
	"city_data_json",
	"lease_id",
	"pos_x",
	"pos_y",
	"pos_z",
	"spawn_x",
	"spawn_y",
	"spawn_z"
]


static func reject_client_state_tampering(payload: Dictionary, extra_forbidden: Array[String] = []) -> Dictionary:
	for k: String in FORBIDDEN_CLIENT_STATE_KEYS:
		if payload.has(k):
			return {
				"ok": false,
				"code": "ERR_CLIENT_STATE_TAMPERING",
				"error": "Client payload cannot specify server-authoritative field '%s'." % k
			}
	for ek: String in extra_forbidden:
		if payload.has(ek):
			return {
				"ok": false,
				"code": "ERR_CLIENT_STATE_TAMPERING",
				"error": "Client payload cannot specify server-authoritative field '%s'." % ek
			}
	return {"ok": true}


static func generate_request_id(prefix: String = "req") -> String:
	var clean_prefix := prefix.strip_edges()
	if clean_prefix.is_empty():
		clean_prefix = "req"
	var rand_hex := Crypto.new().generate_random_bytes(8).hex_encode()
	return "%s_%d_%s" % [clean_prefix, int(Time.get_unix_time_from_system()), rand_hex]


static func make_request(
	message_type: String,
	payload: Dictionary = {},
	shard_id: String = "",
	city_id: String = "",
	request_id: String = "",
	timestamp: int = -1,
	auth_secret: String = ""
) -> Dictionary:
	var req_id := request_id.strip_edges()
	if req_id.is_empty():
		req_id = generate_request_id(message_type)
	var ts := timestamp if timestamp >= 0 else int(Time.get_unix_time_from_system())
	var env := {
		"protocol_version": PROTOCOL_VERSION,
		"message_type": message_type.strip_edges(),
		"request_id": req_id,
		"timestamp": ts,
		"shard_id": shard_id.strip_edges(),
		"city_id": city_id.strip_edges(),
		"payload": payload.duplicate(true)
	}
	var clean_secret := auth_secret.strip_edges()
	if not clean_secret.is_empty():
		env["auth_secret"] = clean_secret
	return env


static func make_response(
	request_id: String,
	message_type: String,
	ok: bool,
	data: Dictionary = {},
	error_code: String = "",
	error_message: String = "",
	timestamp: int = -1
) -> Dictionary:
	var ts := timestamp if timestamp >= 0 else int(Time.get_unix_time_from_system())
	return {
		"protocol_version": PROTOCOL_VERSION,
		"request_id": request_id.strip_edges(),
		"message_type": message_type.strip_edges(),
		"ok": ok,
		"code": error_code.strip_edges(),
		"error": error_message,
		"timestamp": ts,
		"data": data.duplicate(true)
	}


static func make_error_response(
	request_id: String,
	message_type: String,
	error_code: String,
	error_message: String,
	timestamp: int = -1
) -> Dictionary:
	return make_response(request_id, message_type, false, {}, error_code, error_message, timestamp)


static func encode_json(envelope: Dictionary) -> PackedByteArray:
	return JSON.stringify(envelope).to_utf8_buffer()


static func decode_json(raw_bytes: PackedByteArray) -> Dictionary:
	if raw_bytes.is_empty():
		return {"ok": false, "code": "ERR_EMPTY_FRAME", "error": "Empty protocol message."}
	var text := raw_bytes.get_string_from_utf8()
	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		return {"ok": false, "code": "ERR_INVALID_JSON", "error": "Protocol frame must decode to a JSON object."}
	return {"ok": true, "envelope": (parsed as Dictionary).duplicate(true)}


static func _require_non_empty_strings(dict: Dictionary, keys: Array[String]) -> Dictionary:
	for k: String in keys:
		if not dict.has(k):
			return {"ok": false, "code": "ERR_MISSING_FIELD", "error": "Missing required field '%s'." % k}
		var val: Variant = dict[k]
		if typeof(val) != TYPE_STRING or String(val).strip_edges().is_empty():
			return {"ok": false, "code": "ERR_INVALID_FIELD", "error": "Field '%s' must be a non-empty String." % k}
	return {"ok": true}


static func _require_positive_ints(dict: Dictionary, keys: Array[String]) -> Dictionary:
	for k: String in keys:
		if not dict.has(k):
			return {"ok": false, "code": "ERR_MISSING_FIELD", "error": "Missing required field '%s'." % k}
		var val: Variant = dict[k]
		if typeof(val) != TYPE_INT and typeof(val) != TYPE_FLOAT:
			return {"ok": false, "code": "ERR_INVALID_FIELD", "error": "Field '%s' must be an integer." % k}
		if int(val) <= 0:
			return {"ok": false, "code": "ERR_INVALID_FIELD", "error": "Field '%s' must be positive." % k}
	return {"ok": true}


static func _validate_shard_and_city(shard_id: String, city_id: String) -> Dictionary:
	if not WorldTopology.is_valid_shard_id(shard_id):
		return {"ok": false, "code": "ERR_INVALID_SHARD", "error": "Unknown or unsupported official shard_id '%s'." % shard_id}
	if not WorldTopology.is_valid_city_id(city_id):
		return {"ok": false, "code": "ERR_INVALID_CITY", "error": "Unknown or unsupported city_id '%s'." % city_id}
	return {"ok": true}


static func validate_request_envelope(envelope: Dictionary) -> Dictionary:
	if not envelope.has("protocol_version"):
		return {"ok": false, "code": "ERR_MISSING_VERSION", "error": "Missing protocol_version."}
	var ver := int(envelope["protocol_version"])
	if ver != PROTOCOL_VERSION:
		return {"ok": false, "code": "ERR_PROTOCOL_VERSION", "error": "Unsupported protocol_version %d (expected %d)." % [ver, PROTOCOL_VERSION]}

	var req_str := _require_non_empty_strings(envelope, ["message_type", "request_id"])
	if not req_str.get("ok", false):
		return req_str

	var msg_type := String(envelope["message_type"]).strip_edges()
	if not (msg_type in ALL_MESSAGE_TYPES):
		return {"ok": false, "code": "ERR_UNKNOWN_MESSAGE", "error": "Unknown message_type '%s'." % msg_type}

	if not envelope.has("payload") or typeof(envelope["payload"]) != TYPE_DICTIONARY:
		return {"ok": false, "code": "ERR_INVALID_PAYLOAD", "error": "Envelope payload must be a Dictionary."}

	var payload: Dictionary = envelope["payload"]
	if msg_type in CITY_SCOPED_MESSAGES:
		var shard_id := String(envelope.get("shard_id", "")).strip_edges()
		var city_id := String(envelope.get("city_id", "")).strip_edges()
		var sc_check := _validate_shard_and_city(shard_id, city_id)
		if not sc_check.get("ok", false):
			return sc_check

	return validate_payload(msg_type, payload, String(envelope.get("shard_id", "")).strip_edges(), String(envelope.get("city_id", "")).strip_edges())


static func validate_response_envelope(envelope: Dictionary) -> Dictionary:
	if int(envelope.get("protocol_version", -1)) != PROTOCOL_VERSION:
		return {"ok": false, "code": "ERR_PROTOCOL_VERSION", "error": "Invalid response protocol_version."}
	var req_str := _require_non_empty_strings(envelope, ["request_id", "message_type"])
	if not req_str.get("ok", false):
		return req_str
	if not envelope.has("ok") or typeof(envelope["ok"]) != TYPE_BOOL:
		return {"ok": false, "code": "ERR_INVALID_RESPONSE", "error": "Response missing boolean 'ok' field."}
	if not envelope.has("data") or typeof(envelope["data"]) != TYPE_DICTIONARY:
		return {"ok": false, "code": "ERR_INVALID_RESPONSE", "error": "Response missing Dictionary 'data' field."}
	return {"ok": true}


static func validate_payload(message_type: String, payload: Dictionary, env_shard_id: String = "", env_city_id: String = "") -> Dictionary:
	match message_type:
		MSG_HEALTH_PING, MSG_LIST_SHARDS:
			return {"ok": true}
		MSG_REGISTER_CITY:
			return validate_register_city_payload(payload, env_shard_id, env_city_id)
		MSG_HEARTBEAT_CITY:
			return validate_heartbeat_payload(payload, env_shard_id, env_city_id)
		MSG_UNREGISTER_CITY:
			return validate_unregister_city_payload(payload, env_shard_id, env_city_id)
		MSG_AUTH_REGISTER, MSG_AUTH_LOGIN:
			return _require_non_empty_strings(payload, ["username", "password"])
		MSG_AUTH_LOGOUT, MSG_LIST_CHARACTERS:
			return _require_non_empty_strings(payload, ["session_token"])
		MSG_CREATE_CHARACTER:
			var tamper_create := reject_client_state_tampering(payload, ["character_id", "character"])
			if not tamper_create.get("ok", false):
				return tamper_create
			var str_res := _require_non_empty_strings(payload, ["session_token", "name", "shard_id", "starting_city_id"])
			if not str_res.get("ok", false):
				return str_res
			if payload.has("appearance") and typeof(payload["appearance"]) != TYPE_DICTIONARY:
				return {"ok": false, "code": "ERR_INVALID_FIELD", "error": "appearance must be a Dictionary."}
			return _validate_shard_and_city(String(payload["shard_id"]), String(payload["starting_city_id"]))
		MSG_REQUEST_JOIN_TICKET:
			var tamper_jt := reject_client_state_tampering(payload, ["character"])
			if not tamper_jt.get("ok", false):
				return tamper_jt
			var jt_str := _require_non_empty_strings(payload, ["session_token", "shard_id", "city_id"])
			if not jt_str.get("ok", false):
				return jt_str
			var jt_int := _require_positive_ints(payload, ["character_id"])
			if not jt_int.get("ok", false):
				return jt_int
			return _validate_shard_and_city(String(payload["shard_id"]), String(payload["city_id"]))
		MSG_CLAIM_JOIN_TICKET:
			return validate_claim_ticket_payload(payload, env_shard_id, env_city_id)
		MSG_RENEW_LEASE:
			return _require_non_empty_strings(payload, ["lease_id"])
		MSG_COMMIT_STATE:
			return validate_commit_state_payload(payload, env_city_id)
		MSG_BEGIN_CITY_TRANSFER:
			return validate_city_transfer_payload(payload, env_shard_id, env_city_id)
		MSG_ABORT_CITY_TRANSFER:
			return validate_abort_city_transfer_payload(payload, env_city_id)
		MSG_RECOVER_TRANSFER:
			var rec_str := _require_non_empty_strings(payload, ["session_token"])
			if not rec_str.get("ok", false):
				return rec_str
			return _require_positive_ints(payload, ["character_id"])
		MSG_RELEASE_LEASE:
			return validate_release_lease_payload(payload)
		_:
			return {"ok": false, "code": "ERR_UNKNOWN_MESSAGE", "error": "Unsupported message_type '%s'." % message_type}


static func build_register_city_payload(
	shard_id: String,
	city_id: String,
	listen_host: String,
	listen_port: int,
	player_cap: int = WorldTopology.DEFAULT_SHARD_PLAYER_CAP,
	node_instance_id: String = "",
	boot_id: String = ""
) -> Dictionary:
	return {
		"shard_id": shard_id.strip_edges(),
		"city_id": city_id.strip_edges(),
		"listen_host": listen_host.strip_edges(),
		"listen_port": listen_port,
		"player_cap": player_cap,
		"node_instance_id": node_instance_id.strip_edges(),
		"boot_id": boot_id.strip_edges()
	}


static func validate_register_city_payload(payload: Dictionary, env_shard_id: String = "", env_city_id: String = "") -> Dictionary:
	var str_check := _require_non_empty_strings(payload, ["shard_id", "city_id", "listen_host"])
	if not str_check.get("ok", false):
		return str_check
	var int_check := _require_positive_ints(payload, ["listen_port", "player_cap"])
	if not int_check.get("ok", false):
		return int_check
	var shard_id := String(payload["shard_id"]).strip_edges()
	var city_id := String(payload["city_id"]).strip_edges()
	var sc := _validate_shard_and_city(shard_id, city_id)
	if not sc.get("ok", false):
		return sc
	if not env_shard_id.is_empty() and shard_id != env_shard_id:
		return {"ok": false, "code": "ERR_SHARD_MISMATCH", "error": "Payload shard_id must match envelope shard_id."}
	if not env_city_id.is_empty() and city_id != env_city_id:
		return {"ok": false, "code": "ERR_CITY_MISMATCH", "error": "Payload city_id must match envelope city_id."}
	var port := int(payload["listen_port"])
	if port < 1 or port > 65535:
		return {"ok": false, "code": "ERR_INVALID_PORT", "error": "listen_port must be 1..65535."}
	var cap := int(payload["player_cap"])
	if cap > WorldTopology.DEFAULT_SHARD_PLAYER_CAP:
		return {"ok": false, "code": "ERR_INVALID_CAP", "error": "player_cap cannot exceed official shard target (%d)." % WorldTopology.DEFAULT_SHARD_PLAYER_CAP}
	return {"ok": true}


static func build_heartbeat_payload(shard_id: String, city_id: String, active_players: int, uptime_sec: int = 0) -> Dictionary:
	return {
		"shard_id": shard_id.strip_edges(),
		"city_id": city_id.strip_edges(),
		"active_players": maxi(0, active_players),
		"uptime_sec": maxi(0, uptime_sec)
	}


static func validate_heartbeat_payload(payload: Dictionary, env_shard_id: String = "", env_city_id: String = "") -> Dictionary:
	var str_check := _require_non_empty_strings(payload, ["shard_id", "city_id"])
	if not str_check.get("ok", false):
		return str_check
	var shard_id := String(payload["shard_id"]).strip_edges()
	var city_id := String(payload["city_id"]).strip_edges()
	var sc := _validate_shard_and_city(shard_id, city_id)
	if not sc.get("ok", false):
		return sc
	if not env_shard_id.is_empty() and shard_id != env_shard_id:
		return {"ok": false, "code": "ERR_SHARD_MISMATCH", "error": "Heartbeat shard_id mismatch."}
	if not env_city_id.is_empty() and city_id != env_city_id:
		return {"ok": false, "code": "ERR_CITY_MISMATCH", "error": "Heartbeat city_id mismatch."}
	if not payload.has("active_players") or int(payload["active_players"]) < 0:
		return {"ok": false, "code": "ERR_INVALID_FIELD", "error": "active_players must be >= 0."}
	return {"ok": true}


static func build_unregister_city_payload(shard_id: String, city_id: String, reason: String = "shutdown") -> Dictionary:
	return {
		"shard_id": shard_id.strip_edges(),
		"city_id": city_id.strip_edges(),
		"reason": reason.strip_edges()
	}


static func validate_unregister_city_payload(payload: Dictionary, env_shard_id: String = "", env_city_id: String = "") -> Dictionary:
	var str_check := _require_non_empty_strings(payload, ["shard_id", "city_id"])
	if not str_check.get("ok", false):
		return str_check
	var shard_id := String(payload["shard_id"]).strip_edges()
	var city_id := String(payload["city_id"]).strip_edges()
	var sc := _validate_shard_and_city(shard_id, city_id)
	if not sc.get("ok", false):
		return sc
	if not env_shard_id.is_empty() and shard_id != env_shard_id:
		return {"ok": false, "code": "ERR_SHARD_MISMATCH", "error": "Unregister shard_id mismatch."}
	if not env_city_id.is_empty() and city_id != env_city_id:
		return {"ok": false, "code": "ERR_CITY_MISMATCH", "error": "Unregister city_id mismatch."}
	return {"ok": true}


static func build_claim_ticket_payload(join_ticket: String, shard_id: String, city_id: String) -> Dictionary:
	return {
		"join_ticket": join_ticket.strip_edges(),
		"shard_id": shard_id.strip_edges(),
		"city_id": city_id.strip_edges()
	}


static func validate_claim_ticket_payload(payload: Dictionary, env_shard_id: String = "", env_city_id: String = "") -> Dictionary:
	var str_check := _require_non_empty_strings(payload, ["join_ticket", "shard_id", "city_id"])
	if not str_check.get("ok", false):
		return str_check
	var shard_id := String(payload["shard_id"]).strip_edges()
	var city_id := String(payload["city_id"]).strip_edges()
	var sc := _validate_shard_and_city(shard_id, city_id)
	if not sc.get("ok", false):
		return sc
	if not env_shard_id.is_empty() and shard_id != env_shard_id:
		return {"ok": false, "code": "ERR_SHARD_MISMATCH", "error": "Ticket claim shard_id mismatch."}
	if not env_city_id.is_empty() and city_id != env_city_id:
		return {"ok": false, "code": "ERR_CITY_MISMATCH", "error": "Ticket claim city_id mismatch."}
	return {"ok": true}


static func build_commit_state_payload(character_id: int, lease_id: String, city_id: String, patch: Dictionary) -> Dictionary:
	return {
		"character_id": character_id,
		"lease_id": lease_id.strip_edges(),
		"city_id": city_id.strip_edges(),
		"patch": patch.duplicate(true)
	}


static func validate_commit_state_payload(payload: Dictionary, env_city_id: String = "") -> Dictionary:
	var int_check := _require_positive_ints(payload, ["character_id"])
	if not int_check.get("ok", false):
		return int_check
	var str_check := _require_non_empty_strings(payload, ["lease_id", "city_id"])
	if not str_check.get("ok", false):
		return str_check
	var city_id := String(payload["city_id"]).strip_edges()
	if not WorldTopology.is_valid_city_id(city_id):
		return {"ok": false, "code": "ERR_INVALID_CITY", "error": "Invalid city_id '%s'." % city_id}
	if not env_city_id.is_empty() and city_id != env_city_id:
		return {"ok": false, "code": "ERR_CITY_MISMATCH", "error": "Commit city_id mismatch."}
	if not payload.has("patch") or typeof(payload["patch"]) != TYPE_DICTIONARY:
		return {"ok": false, "code": "ERR_INVALID_PATCH", "error": "Commit payload requires a Dictionary 'patch'."}
	return {"ok": true}


static func build_city_transfer_payload(
	character_id: int,
	lease_id: String,
	from_city_id: String,
	to_city_id: String,
	checkpoint_patch: Dictionary = {}
) -> Dictionary:
	return {
		"character_id": character_id,
		"lease_id": lease_id.strip_edges(),
		"from_city_id": from_city_id.strip_edges(),
		"to_city_id": to_city_id.strip_edges(),
		"checkpoint_patch": checkpoint_patch.duplicate(true)
	}


static func validate_city_transfer_payload(payload: Dictionary, env_shard_id: String = "", env_city_id: String = "") -> Dictionary:
	var int_check := _require_positive_ints(payload, ["character_id"])
	if not int_check.get("ok", false):
		return int_check
	var str_check := _require_non_empty_strings(payload, ["lease_id", "from_city_id", "to_city_id"])
	if not str_check.get("ok", false):
		return str_check
	if payload.has("to_shard_id") and String(payload["to_shard_id"]).strip_edges() != env_shard_id:
		return {"ok": false, "code": "ERR_CROSS_SHARD_TRANSFER", "error": "Inter-shard transfer is prohibited."}
	if payload.has("target_shard_id") and String(payload["target_shard_id"]).strip_edges() != env_shard_id:
		return {"ok": false, "code": "ERR_CROSS_SHARD_TRANSFER", "error": "Inter-shard transfer is prohibited."}
	if payload.has("shard_id") and String(payload["shard_id"]).strip_edges() != env_shard_id:
		return {"ok": false, "code": "ERR_SHARD_MISMATCH", "error": "Transfer shard_id mismatch."}
	var from_city := String(payload["from_city_id"]).strip_edges()
	var to_city := String(payload["to_city_id"]).strip_edges()
	if not WorldTopology.is_valid_city_id(from_city) or not WorldTopology.is_valid_city_id(to_city):
		return {"ok": false, "code": "ERR_INVALID_CITY", "error": "Invalid transfer city_id."}
	if from_city == to_city:
		return {"ok": false, "code": "ERR_SAME_CITY", "error": "from_city_id and to_city_id must differ."}
	if not env_city_id.is_empty() and from_city != env_city_id:
		return {"ok": false, "code": "ERR_CITY_MISMATCH", "error": "Transfer source city must match sending city process."}
	if payload.has("checkpoint_patch"):
		if typeof(payload["checkpoint_patch"]) != TYPE_DICTIONARY:
			return {"ok": false, "code": "ERR_INVALID_PATCH", "error": "checkpoint_patch must be a Dictionary."}
		var patch: Dictionary = payload["checkpoint_patch"]
		for forbidden_key: String in ["account_id", "shard_id", "current_city_id", "lease_id", "character_id"]:
			if patch.has(forbidden_key):
				return {"ok": false, "code": "ERR_INVALID_PATCH", "error": "checkpoint_patch cannot override '%s'." % forbidden_key}
	return {"ok": true}


static func build_abort_city_transfer_payload(
	character_id: int,
	lease_id: String,
	from_city_id: String,
	reason: String = "transfer_aborted"
) -> Dictionary:
	return {
		"character_id": character_id,
		"lease_id": lease_id.strip_edges(),
		"from_city_id": from_city_id.strip_edges(),
		"reason": reason.strip_edges()
	}


static func validate_abort_city_transfer_payload(payload: Dictionary, env_city_id: String = "") -> Dictionary:
	var int_check := _require_positive_ints(payload, ["character_id"])
	if not int_check.get("ok", false):
		return int_check
	var str_check := _require_non_empty_strings(payload, ["lease_id", "from_city_id"])
	if not str_check.get("ok", false):
		return str_check
	var from_city := String(payload["from_city_id"]).strip_edges()
	if not WorldTopology.is_valid_city_id(from_city):
		return {"ok": false, "code": "ERR_INVALID_CITY", "error": "Invalid abort from_city_id."}
	if not env_city_id.is_empty() and from_city != env_city_id:
		return {"ok": false, "code": "ERR_CITY_MISMATCH", "error": "Abort source city must match sending city process."}
	return {"ok": true}


static func build_release_lease_payload(character_id: int, lease_id: String, checkpoint_patch: Dictionary = {}) -> Dictionary:
	return {
		"character_id": character_id,
		"lease_id": lease_id.strip_edges(),
		"checkpoint_patch": checkpoint_patch.duplicate(true)
	}


static func validate_release_lease_payload(payload: Dictionary) -> Dictionary:
	var int_check := _require_positive_ints(payload, ["character_id"])
	if not int_check.get("ok", false):
		return int_check
	var str_check := _require_non_empty_strings(payload, ["lease_id"])
	if not str_check.get("ok", false):
		return str_check
	if payload.has("checkpoint_patch") and typeof(payload["checkpoint_patch"]) != TYPE_DICTIONARY:
		return {"ok": false, "code": "ERR_INVALID_PATCH", "error": "checkpoint_patch must be a Dictionary."}
	return {"ok": true}
