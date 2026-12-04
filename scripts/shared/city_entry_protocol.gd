class_name CityEntryProtocol
extends RefCounted
## Typed Client <-> City Simulation Entry protocol (versioned, tamper-checked).
## Clients present only a single-use join_ticket; authoritative character state comes from Gateway.

const PROTOCOL_VERSION := 1

const MSG_CITY_ENTER := "city_enter"
const MSG_CITY_LEAVE := "city_leave"
const MSG_CITY_TRANSFER := "city_transfer"
const MSG_CITY_ABORT_TRANSFER := "city_abort_transfer"
const MSG_REFRESH_SIM_TOKEN := "city_refresh_sim_token"


static func make_enter_request(join_ticket: String, extra_fields: Dictionary = {}, request_id: String = "") -> Dictionary:
	var payload := extra_fields.duplicate(true)
	payload["join_ticket"] = join_ticket.strip_edges()
	var req_id := request_id.strip_edges()
	if req_id.is_empty():
		req_id = GatewayProtocol.generate_request_id(MSG_CITY_ENTER)
	return {
		"protocol_version": PROTOCOL_VERSION,
		"message_type": MSG_CITY_ENTER,
		"request_id": req_id,
		"timestamp": int(Time.get_unix_time_from_system()),
		"payload": payload
	}


static func make_leave_request(character_id: int, request_id: String = "") -> Dictionary:
	var req_id := request_id.strip_edges()
	if req_id.is_empty():
		req_id = GatewayProtocol.generate_request_id(MSG_CITY_LEAVE)
	return {
		"protocol_version": PROTOCOL_VERSION,
		"message_type": MSG_CITY_LEAVE,
		"request_id": req_id,
		"timestamp": int(Time.get_unix_time_from_system()),
		"payload": {
			"character_id": character_id
		}
	}


static func make_transfer_request(
	character_id: int,
	to_city_id: String,
	extra_fields: Dictionary = {},
	request_id: String = ""
) -> Dictionary:
	var payload := extra_fields.duplicate(true)
	payload["character_id"] = character_id
	payload["to_city_id"] = to_city_id.strip_edges()
	var req_id := request_id.strip_edges()
	if req_id.is_empty():
		req_id = GatewayProtocol.generate_request_id(MSG_CITY_TRANSFER)
	return {
		"protocol_version": PROTOCOL_VERSION,
		"message_type": MSG_CITY_TRANSFER,
		"request_id": req_id,
		"timestamp": int(Time.get_unix_time_from_system()),
		"payload": payload
	}


static func make_abort_transfer_request(character_id: int, request_id: String = "") -> Dictionary:
	var req_id := request_id.strip_edges()
	if req_id.is_empty():
		req_id = GatewayProtocol.generate_request_id(MSG_CITY_ABORT_TRANSFER)
	return {
		"protocol_version": PROTOCOL_VERSION,
		"message_type": MSG_CITY_ABORT_TRANSFER,
		"request_id": req_id,
		"timestamp": int(Time.get_unix_time_from_system()),
		"payload": {
			"character_id": character_id
		}
	}


static func make_refresh_sim_token_request(character_id: int, request_id: String = "") -> Dictionary:
	var req_id := request_id.strip_edges()
	if req_id.is_empty():
		req_id = GatewayProtocol.generate_request_id(MSG_REFRESH_SIM_TOKEN)
	return {
		"protocol_version": PROTOCOL_VERSION,
		"message_type": MSG_REFRESH_SIM_TOKEN,
		"request_id": req_id,
		"timestamp": int(Time.get_unix_time_from_system()),
		"payload": {
			"character_id": character_id
		}
	}


static func validate_client_request(request: Dictionary) -> Dictionary:
	if int(request.get("protocol_version", -1)) != PROTOCOL_VERSION:
		return {"ok": false, "code": "ERR_PROTOCOL_VERSION", "error": "Unsupported city entry protocol_version."}
	var msg_type := String(request.get("message_type", "")).strip_edges()
	var req_id := String(request.get("request_id", "")).strip_edges()
	if msg_type.is_empty() or req_id.is_empty():
		return {"ok": false, "code": "ERR_INVALID_REQUEST", "error": "Missing message_type or request_id."}
	if not request.has("payload") or typeof(request["payload"]) != TYPE_DICTIONARY:
		return {"ok": false, "code": "ERR_INVALID_PAYLOAD", "error": "Payload must be a Dictionary."}

	var payload: Dictionary = request["payload"]
	if msg_type == MSG_CITY_ENTER:
		var tamper := GatewayProtocol.reject_client_state_tampering(
			payload,
			["character_id", "shard_id", "city_id", "character", "spawn", "session_token"]
		)
		if not tamper.get("ok", false):
			return tamper
		if String(payload.get("join_ticket", "")).strip_edges().is_empty():
			return {"ok": false, "code": "ERR_INVALID_TICKET", "error": "join_ticket is required."}
		return {"ok": true}
	if msg_type == MSG_CITY_LEAVE:
		if int(payload.get("character_id", 0)) <= 0:
			return {"ok": false, "code": "ERR_INVALID_REQUEST", "error": "character_id must be positive."}
		return {"ok": true}
	if msg_type == MSG_CITY_TRANSFER:
		var xfer_tamper := GatewayProtocol.reject_client_state_tampering(
			payload,
			["shard_id", "from_city_id", "city_id", "to_shard_id", "target_shard_id", "character", "spawn", "session_token", "join_ticket", "transfer_ticket"]
		)
		if not xfer_tamper.get("ok", false):
			return xfer_tamper
		if int(payload.get("character_id", 0)) <= 0:
			return {"ok": false, "code": "ERR_INVALID_REQUEST", "error": "character_id must be positive."}
		var dest := String(payload.get("to_city_id", "")).strip_edges()
		if dest.is_empty() or not WorldTopology.is_valid_city_id(dest):
			return {"ok": false, "code": "ERR_INVALID_CITY", "error": "Unsupported destination city '%s'." % dest}
		return {"ok": true}
	if msg_type == MSG_CITY_ABORT_TRANSFER:
		var ab_tamper := GatewayProtocol.reject_client_state_tampering(payload)
		if not ab_tamper.get("ok", false):
			return ab_tamper
		if int(payload.get("character_id", 0)) <= 0:
			return {"ok": false, "code": "ERR_INVALID_REQUEST", "error": "character_id must be positive."}
		return {"ok": true}
	if msg_type == MSG_REFRESH_SIM_TOKEN:
		var rf_tamper := GatewayProtocol.reject_client_state_tampering(
			payload,
			["shard_id", "city_id", "session_token", "sim_token", "entity_id", "spawn"]
		)
		if not rf_tamper.get("ok", false):
			return rf_tamper
		if int(payload.get("character_id", 0)) <= 0:
			return {"ok": false, "code": "ERR_INVALID_REQUEST", "error": "character_id must be positive."}
		return {"ok": true}

	return {"ok": false, "code": "ERR_UNKNOWN_MESSAGE", "error": "Unsupported city entry message '%s'." % msg_type}


static func make_response(request_id: String, message_type: String, ok: bool, data: Dictionary = {}, code: String = "", error: String = "") -> Dictionary:
	return {
		"protocol_version": PROTOCOL_VERSION,
		"request_id": request_id.strip_edges(),
		"message_type": message_type.strip_edges(),
		"ok": ok,
		"code": code.strip_edges(),
		"error": error,
		"timestamp": int(Time.get_unix_time_from_system()),
		"data": data.duplicate(true)
	}
