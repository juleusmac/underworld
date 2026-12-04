class_name GatewayCityRegistry
extends RefCounted
## Authoritative Gateway registry tracking Oakland and Chicago nodes per official shard.
## Manages registration, heartbeat renewal, missed-heartbeat staleness, disconnects, and reconnects.

enum NodeState {
	ONLINE,
	STALE,
	DISCONNECTED
}

const DEFAULT_HEARTBEAT_TIMEOUT_SEC := 15

var _heartbeat_timeout_sec: int = DEFAULT_HEARTBEAT_TIMEOUT_SEC
var _nodes: Dictionary = {}


func _init(heartbeat_timeout_sec: int = DEFAULT_HEARTBEAT_TIMEOUT_SEC) -> void:
	_heartbeat_timeout_sec = maxi(1, heartbeat_timeout_sec)


func set_heartbeat_timeout_sec(timeout_sec: int) -> void:
	_heartbeat_timeout_sec = maxi(1, timeout_sec)


static func _node_key(shard_id: String, city_id: String) -> String:
	return "%s/%s" % [shard_id.strip_edges(), city_id.strip_edges()]


static func state_to_string(st: NodeState) -> String:
	match st:
		NodeState.ONLINE:
			return "ONLINE"
		NodeState.STALE:
			return "STALE"
		NodeState.DISCONNECTED:
			return "DISCONNECTED"
		_:
			return "UNKNOWN"


func clear() -> void:
	_nodes.clear()


func register_node(payload: Dictionary, peer_id: String = "local", now_ts: int = -1) -> Dictionary:
	var val_res := GatewayProtocol.validate_register_city_payload(payload)
	if not val_res.get("ok", false):
		return val_res

	var shard_id := String(payload["shard_id"]).strip_edges()
	var city_id := String(payload["city_id"]).strip_edges()
	var listen_host := String(payload["listen_host"]).strip_edges()
	var listen_port := int(payload["listen_port"])
	var player_cap := int(payload["player_cap"])
	var node_instance_id := String(payload.get("node_instance_id", "")).strip_edges()
	if node_instance_id.is_empty():
		node_instance_id = "%s_%s_%s" % [shard_id, city_id, peer_id]

	var ts := now_ts if now_ts >= 0 else int(Time.get_unix_time_from_system())
	sweep_missed_heartbeats(ts)

	var key := _node_key(shard_id, city_id)
	var reconnected := false
	var replaced_crashed_instance := false
	var reconnect_count := 0
	var active_players := 0
	var boot_id := String(payload.get("boot_id", "")).strip_edges()

	if _nodes.has(key):
		var existing: Dictionary = _nodes[key]
		var existing_state := int(existing["state"]) as NodeState
		if existing_state == NodeState.ONLINE:
			return {
				"ok": false,
				"code": "ERR_DUPLICATE_CITY_REGISTRATION",
				"error": "City node '%s' is already registered and ONLINE." % key
			}
		var prev_boot_id := String(existing.get("boot_id", ""))
		if not prev_boot_id.is_empty() and not boot_id.is_empty() and prev_boot_id != boot_id:
			replaced_crashed_instance = true
		reconnected = true
		reconnect_count = int(existing.get("reconnect_count", 0)) + 1

	var entry := {
		"key": key,
		"shard_id": shard_id,
		"city_id": city_id,
		"node_instance_id": node_instance_id,
		"boot_id": boot_id,
		"listen_host": listen_host,
		"listen_port": listen_port,
		"shard_player_cap": WorldTopology.DEFAULT_SHARD_PLAYER_CAP,
		"reported_cap": player_cap,
		"peer_id": peer_id,
		"state": NodeState.ONLINE,
		"active_players": active_players,
		"uptime_sec": 0,
		"registered_at": ts,
		"last_heartbeat_at": ts,
		"reconnect_count": reconnect_count,
		"disconnect_reason": ""
	}
	_nodes[key] = entry

	var out := entry.duplicate(true)
	out["state_name"] = state_to_string(NodeState.ONLINE)
	out["reconnected"] = reconnected
	out["replaced_crashed_instance"] = replaced_crashed_instance
	return {"ok": true, "node": out}


func record_heartbeat(payload: Dictionary, peer_id: String = "local", now_ts: int = -1) -> Dictionary:
	var val_res := GatewayProtocol.validate_heartbeat_payload(payload)
	if not val_res.get("ok", false):
		return val_res

	var shard_id := String(payload["shard_id"]).strip_edges()
	var city_id := String(payload["city_id"]).strip_edges()
	var key := _node_key(shard_id, city_id)
	var ts := now_ts if now_ts >= 0 else int(Time.get_unix_time_from_system())

	sweep_missed_heartbeats(ts)

	if not _nodes.has(key):
		return {"ok": false, "code": "ERR_CITY_NOT_REGISTERED", "error": "City node '%s' is not registered." % key}

	var entry: Dictionary = _nodes[key]
	var st := int(entry["state"]) as NodeState
	if st == NodeState.DISCONNECTED:
		return {"ok": false, "code": "ERR_CITY_DISCONNECTED", "error": "City node '%s' is DISCONNECTED; re-registration required." % key}
	if st == NodeState.STALE:
		return {"ok": false, "code": "ERR_CITY_STALE_REREGISTER_REQUIRED", "error": "City node '%s' missed heartbeats; re-registration required." % key}

	if String(entry["peer_id"]) != peer_id:
		return {"ok": false, "code": "ERR_CITY_IDENTITY_MISMATCH", "error": "Heartbeat peer does not own '%s'." % key}

	entry["last_heartbeat_at"] = ts
	entry["active_players"] = maxi(0, int(payload["active_players"]))
	entry["uptime_sec"] = maxi(0, int(payload.get("uptime_sec", 0)))

	var out := entry.duplicate(true)
	out["state_name"] = state_to_string(NodeState.ONLINE)
	return {"ok": true, "node": out}


func unregister_node(payload: Dictionary, peer_id: String = "local", now_ts: int = -1) -> Dictionary:
	var val_res := GatewayProtocol.validate_unregister_city_payload(payload)
	if not val_res.get("ok", false):
		return val_res

	var shard_id := String(payload["shard_id"]).strip_edges()
	var city_id := String(payload["city_id"]).strip_edges()
	var key := _node_key(shard_id, city_id)
	if not _nodes.has(key):
		return {"ok": false, "code": "ERR_CITY_NOT_REGISTERED", "error": "City node '%s' is not registered." % key}

	var entry: Dictionary = _nodes[key]
	if not peer_id.is_empty() and String(entry["peer_id"]) != peer_id and int(entry["state"]) == NodeState.ONLINE:
		return {"ok": false, "code": "ERR_CITY_IDENTITY_MISMATCH", "error": "Unregister peer does not own '%s'." % key}

	var ts := now_ts if now_ts >= 0 else int(Time.get_unix_time_from_system())
	entry["state"] = NodeState.DISCONNECTED
	entry["disconnect_reason"] = String(payload.get("reason", "unregister"))
	entry["disconnected_at"] = ts

	return {"ok": true, "key": key, "state_name": state_to_string(NodeState.DISCONNECTED)}


func handle_peer_disconnected(peer_id: String, now_ts: int = -1) -> Array[String]:
	var affected: Array[String] = []
	if peer_id.is_empty():
		return affected
	var ts := now_ts if now_ts >= 0 else int(Time.get_unix_time_from_system())
	for key_var: Variant in _nodes.keys():
		var key := String(key_var)
		var entry: Dictionary = _nodes[key]
		if String(entry["peer_id"]) == peer_id and int(entry["state"]) == NodeState.ONLINE:
			entry["state"] = NodeState.DISCONNECTED
			entry["disconnect_reason"] = "peer_disconnected"
			entry["disconnected_at"] = ts
			affected.append(key)
	return affected


func sweep_missed_heartbeats(now_ts: int = -1) -> Array[String]:
	var timed_out: Array[String] = []
	var ts := now_ts if now_ts >= 0 else int(Time.get_unix_time_from_system())
	for key_var: Variant in _nodes.keys():
		var key := String(key_var)
		var entry: Dictionary = _nodes[key]
		if int(entry["state"]) == NodeState.ONLINE:
			var elapsed := ts - int(entry["last_heartbeat_at"])
			if elapsed > _heartbeat_timeout_sec:
				entry["state"] = NodeState.STALE
				entry["disconnect_reason"] = "heartbeat_timeout"
				entry["disconnected_at"] = ts
				timed_out.append(key)
	return timed_out


func is_city_available(shard_id: String, city_id: String, now_ts: int = -1) -> bool:
	if now_ts >= 0:
		sweep_missed_heartbeats(now_ts)
	var key := _node_key(shard_id, city_id)
	if not _nodes.has(key):
		return false
	return int(_nodes[key]["state"]) == NodeState.ONLINE


func verify_city_peer(shard_id: String, city_id: String, peer_id: String, now_ts: int = -1) -> Dictionary:
	if now_ts >= 0:
		sweep_missed_heartbeats(now_ts)
	var key := _node_key(shard_id, city_id)
	if not _nodes.has(key):
		return {"ok": false, "code": "ERR_CITY_UNAVAILABLE", "error": "City node '%s' is not registered." % key}
	var entry: Dictionary = _nodes[key]
	if int(entry["state"]) != NodeState.ONLINE:
		return {"ok": false, "code": "ERR_CITY_UNAVAILABLE", "error": "City node '%s' is currently %s." % [key, state_to_string(int(entry["state"]) as NodeState)]}
	if String(entry["peer_id"]) != peer_id:
		return {"ok": false, "code": "ERR_UNAUTHORIZED_CITY_CLAIM", "error": "Caller peer '%s' is not authorized for city '%s'." % [peer_id, key]}
	return {"ok": true}


func get_public_city_endpoint(shard_id: String, city_id: String) -> Dictionary:
	var key := _node_key(shard_id, city_id)
	if not _nodes.has(key):
		return {}
	var entry: Dictionary = _nodes[key]
	if int(entry["state"]) != NodeState.ONLINE:
		return {}
	return {
		"city_host": String(entry["listen_host"]),
		"city_port": int(entry["listen_port"])
	}


func get_node_info(shard_id: String, city_id: String) -> Dictionary:
	var key := _node_key(shard_id, city_id)
	if not _nodes.has(key):
		return {}
	var out: Dictionary = (_nodes[key] as Dictionary).duplicate(true)
	out["state_name"] = state_to_string(int(out["state"]) as NodeState)
	return out


func get_shard_summary(shard_id: String, lease_population: int = -1) -> Dictionary:
	var cities := {}
	var reported_total := 0
	var online_count := 0
	for city_id: String in WorldTopology.CITIES_PER_SHARD:
		var info := get_node_info(shard_id, city_id)
		if info.is_empty():
			cities[city_id] = {"registered": false, "available": false, "state_name": "OFFLINE", "active_players": 0}
		else:
			var is_online := int(info["state"]) == NodeState.ONLINE
			if is_online:
				online_count += 1
				reported_total += int(info.get("active_players", 0))
			cities[city_id] = {
				"registered": true,
				"available": is_online,
				"state_name": String(info["state_name"]),
				"listen_host": String(info["listen_host"]),
				"listen_port": int(info["listen_port"]),
				"active_players": int(info.get("active_players", 0)),
				"reconnect_count": int(info.get("reconnect_count", 0)),
				"disconnect_reason": String(info.get("disconnect_reason", ""))
			}
	return {
		"shard_id": shard_id,
		"player_cap": WorldTopology.DEFAULT_SHARD_PLAYER_CAP,
		"active_players": lease_population if lease_population >= 0 else reported_total,
		"reported_city_players": reported_total,
		"online_cities": online_count,
		"cities": cities
	}


func get_all_shards_summary(session_service: GatewaySessionService = null, now_ts: int = -1) -> Array[Dictionary]:
	if now_ts >= 0:
		sweep_missed_heartbeats(now_ts)
	var list: Array[Dictionary] = []
	for shard_id: String in WorldTopology.LAUNCH_OFFICIAL_SHARDS:
		var pop := -1
		if session_service != null:
			var pop_res := session_service.get_shard_population(shard_id, now_ts)
			if pop_res.get("ok", false):
				pop = int(pop_res.get("active_count", 0))
		list.append(get_shard_summary(shard_id, pop))
	return list


func get_online_city_count() -> int:
	var count := 0
	for key_var: Variant in _nodes.keys():
		var entry: Dictionary = _nodes[String(key_var)]
		if int(entry["state"]) == NodeState.ONLINE:
			count += 1
	return count
