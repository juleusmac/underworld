class_name GatewayServer
extends RefCounted
## Authoritative Gateway process controller: lifecycle, locking, health reporting, and TCP framing.

enum State {
	STOPPED,
	STARTING,
	READY,
	FAILED,
	STOPPING
}

var _state: State = State.STOPPED
var _config: GatewayConfig = null
var _instance_lock: GatewayInstanceLock = GatewayInstanceLock.new()
var _persistence: GatewayPersistence = GatewayPersistence.new()
var _auth_service: GatewayAuthService = null
var _character_service: GatewayCharacterService = null
var _session_service: GatewaySessionService = null
var _city_registry: GatewayCityRegistry = GatewayCityRegistry.new()

var _tcp_server: TCPServer = null
var _peers: Array[Dictionary] = []
var _next_peer_seq: int = 0
var _started_at: int = 0
var _last_lease_sweep_at: int = 0
var _last_error: String = ""


func get_state() -> State:
	return _state


func get_state_name() -> String:
	match _state:
		State.STOPPED:
			return "STOPPED"
		State.STARTING:
			return "STARTING"
		State.READY:
			return "READY"
		State.FAILED:
			return "FAILED"
		State.STOPPING:
			return "STOPPING"
		_:
			return "UNKNOWN"


func is_ready() -> bool:
	return (
		_state == State.READY
		and _instance_lock.is_locked()
		and _persistence.is_ready()
		and _auth_service != null
		and _character_service != null
		and _session_service != null
	)


func get_last_error() -> String:
	return _last_error


func get_auth_service() -> GatewayAuthService:
	return _auth_service


func get_character_service() -> GatewayCharacterService:
	return _character_service


func get_session_service() -> GatewaySessionService:
	return _session_service


func get_city_registry() -> GatewayCityRegistry:
	return _city_registry


func startup(config: GatewayConfig) -> Dictionary:
	_last_error = ""
	if _state == State.READY:
		return {"ok": true, "already_running": true, "health": get_health_report()}
	if _state == State.STARTING or _state == State.STOPPING:
		_last_error = "Gateway cannot start while in state %s." % get_state_name()
		return {"ok": false, "code": "ERR_INVALID_STATE", "error": _last_error}

	_state = State.STARTING
	if config == null:
		_fail_startup("GatewayConfig is required.")
		return {"ok": false, "code": "ERR_INVALID_CONFIG", "error": _last_error}

	var cfg_check := config.validate()
	if not cfg_check.get("ok", false):
		_fail_startup(String(cfg_check.get("error", "Invalid GatewayConfig.")))
		return {"ok": false, "code": String(cfg_check.get("code", "ERR_INVALID_CONFIG")), "error": _last_error}

	_config = config
	var resolved_dir := String(cfg_check["resolved_db_dir"])

	# 1. Claim exclusive instance lock before touching SQLite.
	var lock_res := _instance_lock.acquire(resolved_dir, config.listen_host, config.listen_port)
	if not lock_res.get("ok", false):
		_fail_startup(String(lock_res.get("error", "Failed acquiring Gateway instance lock.")), false)
		return {
			"ok": false,
			"code": String(lock_res.get("code", "ERR_GATEWAY_LOCKED")),
			"error": _last_error
		}

	# 2. Initialize single-writer SQLite persistence, integrity check, migrations, and stale session recovery.
	var db_res := _persistence.startup(
		resolved_dir,
		config.synchronous_mode,
		config.auto_recover_corrupt,
		config.busy_timeout_ms
	)
	if not db_res.get("ok", false):
		_fail_startup(String(db_res.get("error", "Gateway persistence startup failed.")), true)
		return {
			"ok": false,
			"code": "ERR_PERSISTENCE_STARTUP",
			"error": _last_error,
			"corrupted": db_res.get("corrupted", false)
		}

	# 3. Construct authoritative domain services ONLY after DB is verified ready.
	_city_registry = GatewayCityRegistry.new(config.city_heartbeat_timeout_sec)
	_auth_service = GatewayAuthService.new(_persistence, config.pbkdf2_iterations)
	_character_service = GatewayCharacterService.new(_persistence)
	_session_service = GatewaySessionService.new(_persistence, _city_registry)

	# 4. Bind TCP listener if networking is enabled.
	if config.enable_network:
		var srv := TCPServer.new()
		var listen_err := srv.listen(config.listen_port, config.listen_host)
		if listen_err != OK:
			_fail_startup("Failed binding Gateway TCP listener on %s:%d (err=%d)." % [
				config.listen_host, config.listen_port, listen_err
			], true)
			return {"ok": false, "code": "ERR_LISTEN_FAILED", "error": _last_error}
		_tcp_server = srv

	_started_at = int(Time.get_unix_time_from_system())
	_state = State.READY

	return {
		"ok": true,
		"health": get_health_report(),
		"recovered_stale_lock": lock_res.get("recovered_stale", false),
		"recovered_from_backup": db_res.get("recovered_from_backup", false),
		"cleared_stale_leases": db_res.get("cleared_stale_leases", 0)
	}


func _fail_startup(err_msg: String, release_lock: bool = true) -> void:
	_last_error = err_msg
	_state = State.FAILED
	_close_network()
	_clear_services()
	if _persistence.is_ready():
		_persistence.shutdown(false)
	if release_lock and _instance_lock.is_locked():
		_instance_lock.release()


func shutdown() -> Dictionary:
	if _state == State.STOPPED:
		return {"ok": true, "already_stopped": true}

	_state = State.STOPPING
	_last_error = ""
	_close_network()
	_clear_services()

	var create_bak := _config.create_shutdown_backup if _config != null else true
	var shut_res := _persistence.shutdown(create_bak)
	var lock_ok := _instance_lock.release()

	_started_at = 0
	_state = State.STOPPED

	if not shut_res.get("ok", false):
		_last_error = String(shut_res.get("error", "Persistence shutdown failed."))
		return {"ok": false, "error": _last_error, "lock_released": lock_ok}
	if not lock_ok:
		_last_error = "Failed releasing Gateway instance lock."
		return {"ok": false, "error": _last_error, "lock_released": false}

	return {
		"ok": true,
		"lock_released": true,
		"shutdown_backup_path": shut_res.get("shutdown_backup_path", "")
	}


func _clear_services() -> void:
	_auth_service = null
	_character_service = null
	_session_service = null
	_city_registry.clear()


func _close_network() -> void:
	for entry: Dictionary in _peers:
		var peer := entry.get("peer") as StreamPeerTCP
		if peer != null:
			peer.disconnect_from_host()
	_peers.clear()
	if _tcp_server != null:
		_tcp_server.stop()
		_tcp_server = null


func get_health_report() -> Dictionary:
	var ready := is_ready()
	var uptime := maxi(0, int(Time.get_unix_time_from_system()) - _started_at) if ready else 0
	return {
		"ready": ready,
		"state": get_state_name(),
		"pid": OS.get_process_id(),
		"uptime_sec": uptime,
		"sqlite_version": _persistence.get_store_version() if ready else "",
		"schema_version": _persistence.get_schema_version() if ready else -1,
		"db_path": _persistence.get_db_path() if ready else "",
		"listen_host": _config.listen_host if _config != null else "",
		"listen_port": _config.listen_port if (_config != null and _config.enable_network) else 0,
		"active_connections": _peers.size(),
		"online_cities": _city_registry.get_online_city_count() if ready else 0,
		"shards": _city_registry.get_all_shards_summary(_session_service) if ready else [],
		"last_error": _last_error
	}


func tick_maintenance(now_ts: int = -1) -> Dictionary:
	if not is_ready():
		return {"ok": false, "timed_out_cities": [], "cleared_leases": 0}
	var effective_now := now_ts if now_ts >= 0 else int(Time.get_unix_time_from_system())
	var timed_out := _city_registry.sweep_missed_heartbeats(effective_now)
	var sweep_res := _session_service.sweep_expired_leases(effective_now)
	_last_lease_sweep_at = effective_now
	return {
		"ok": true,
		"timed_out_cities": timed_out,
		"cleared_leases": int(sweep_res.get("cleared_leases", 0))
	}


func poll_network(now_ts: int = -1) -> int:
	if not is_ready() or _tcp_server == null:
		return 0

	var effective_now := now_ts if now_ts >= 0 else int(Time.get_unix_time_from_system())
	_city_registry.sweep_missed_heartbeats(effective_now)
	if _last_lease_sweep_at == 0 or effective_now - _last_lease_sweep_at >= 2:
		_session_service.sweep_expired_leases(effective_now)
		_last_lease_sweep_at = effective_now

	while _tcp_server.is_connection_available():
		var client := _tcp_server.take_connection()
		if client != null:
			client.set_no_delay(true)
			_next_peer_seq += 1
			_peers.append({
				"peer_id": "tcp_%d" % _next_peer_seq,
				"peer": client,
				"buffer": PackedByteArray()
			})

	var handled := 0
	var keep_peers: Array[Dictionary] = []
	for entry: Dictionary in _peers:
		var peer_id := String(entry["peer_id"])
		var peer := entry["peer"] as StreamPeerTCP
		var buf: PackedByteArray = entry["buffer"]
		var drain := GatewayTcpCodec.drain_incoming_envelopes(peer, buf)
		if drain.get("disconnected", false):
			_city_registry.handle_peer_disconnected(peer_id, now_ts)
			if peer != null:
				peer.disconnect_from_host()
			continue

		entry["buffer"] = drain["buffer"]
		var envelopes: Array = drain["envelopes"]
		var close_peer := false
		for req_var: Variant in envelopes:
			var req: Dictionary = req_var as Dictionary
			var resp := handle_request(req, peer_id, now_ts)
			var send_err := GatewayTcpCodec.send_envelope(peer, resp)
			if send_err != OK:
				close_peer = true
				break
			handled += 1

		if close_peer:
			_city_registry.handle_peer_disconnected(peer_id, now_ts)
			peer.disconnect_from_host()
		else:
			keep_peers.append(entry)

	_peers = keep_peers
	return handled


func _is_city_authorized(request: Dictionary) -> bool:
	if _config == null or _config.internal_secret.is_empty():
		return true
	var provided := String(request.get("auth_secret", "")).strip_edges().to_utf8_buffer()
	var expected := _config.internal_secret.to_utf8_buffer()
	return GatewayAuthService.constant_time_equals(provided, expected)


func _require_authenticated_account(payload: Dictionary, now_ts: int) -> Dictionary:
	var token := String(payload.get("session_token", "")).strip_edges()
	return _auth_service.validate_session_token(token, now_ts)


func _reply_from_service(req_id: String, msg_type: String, res: Dictionary) -> Dictionary:
	if not res.get("ok", false):
		return GatewayProtocol.make_error_response(
			req_id,
			msg_type,
			String(res.get("code", "ERR_INTERNAL")),
			String(res.get("error", "Operation failed."))
		)
	var data := res.duplicate(true)
	data.erase("ok")
	return GatewayProtocol.make_response(req_id, msg_type, true, data)


func handle_request(request: Dictionary, peer_id: String = "local", now_ts: int = -1) -> Dictionary:
	var req_id := String(request.get("request_id", "")).strip_edges()
	var msg_type := String(request.get("message_type", "")).strip_edges()

	var valid := GatewayProtocol.validate_request_envelope(request)
	if not valid.get("ok", false):
		return GatewayProtocol.make_error_response(
			req_id,
			msg_type,
			String(valid.get("code", "ERR_INVALID_REQUEST")),
			String(valid.get("error", "Invalid request envelope."))
		)

	if not is_ready():
		return GatewayProtocol.make_error_response(
			req_id,
			msg_type,
			"ERR_GATEWAY_NOT_READY",
			"Gateway is not ready (state=%s)." % get_state_name()
		)

	if msg_type in GatewayProtocol.CITY_SCOPED_MESSAGES and not _is_city_authorized(request):
		return GatewayProtocol.make_error_response(
			req_id,
			msg_type,
			"ERR_UNAUTHORIZED_CITY",
			"Invalid or missing Gateway internal authorization secret."
		)

	var payload: Dictionary = request["payload"]
	match msg_type:
		GatewayProtocol.MSG_HEALTH_PING:
			return GatewayProtocol.make_response(req_id, msg_type, true, get_health_report())
		GatewayProtocol.MSG_LIST_SHARDS:
			if payload.has("session_token"):
				var auth_check := _require_authenticated_account(payload, now_ts)
				if not auth_check.get("ok", false):
					return _reply_from_service(req_id, msg_type, auth_check)
			var shards := _city_registry.get_all_shards_summary(_session_service, now_ts)
			return GatewayProtocol.make_response(req_id, msg_type, true, {"shards": shards})
		GatewayProtocol.MSG_REGISTER_CITY:
			var reg_city_res := _city_registry.register_node(payload, peer_id, now_ts)
			if reg_city_res.get("ok", false) and bool(reg_city_res.get("node", {}).get("replaced_crashed_instance", false)):
				var reg_node: Dictionary = reg_city_res["node"]
				_session_service.clear_orphaned_city_leases(String(reg_node["shard_id"]), String(reg_node["city_id"]))
			return _reply_from_service(req_id, msg_type, reg_city_res)
		GatewayProtocol.MSG_HEARTBEAT_CITY:
			return _reply_from_service(req_id, msg_type, _city_registry.record_heartbeat(payload, peer_id, now_ts))
		GatewayProtocol.MSG_UNREGISTER_CITY:
			return _reply_from_service(req_id, msg_type, _city_registry.unregister_node(payload, peer_id, now_ts))
		GatewayProtocol.MSG_AUTH_REGISTER:
			var reg_res := _auth_service.register_account(
				String(payload["username"]),
				String(payload["password"]),
				now_ts,
				req_id
			)
			return _reply_from_service(req_id, msg_type, reg_res)
		GatewayProtocol.MSG_AUTH_LOGIN:
			var login_res := _auth_service.authenticate(
				String(payload["username"]),
				String(payload["password"]),
				_config.account_session_ttl_sec,
				now_ts
			)
			return _reply_from_service(req_id, msg_type, login_res)
		GatewayProtocol.MSG_AUTH_LOGOUT:
			return _reply_from_service(req_id, msg_type, _auth_service.revoke_session_token(String(payload["session_token"])))
		GatewayProtocol.MSG_LIST_CHARACTERS:
			var auth_list := _require_authenticated_account(payload, now_ts)
			if not auth_list.get("ok", false):
				return _reply_from_service(req_id, msg_type, auth_list)
			return _reply_from_service(req_id, msg_type, _character_service.list_characters(int(auth_list["account_id"])))
		GatewayProtocol.MSG_CREATE_CHARACTER:
			var auth_create := _require_authenticated_account(payload, now_ts)
			if not auth_create.get("ok", false):
				return _reply_from_service(req_id, msg_type, auth_create)
			var appearance: Dictionary = (payload.get("appearance", {}) as Dictionary) if typeof(payload.get("appearance", {})) == TYPE_DICTIONARY else {}
			var create_res := _character_service.create_character(
				int(auth_create["account_id"]),
				String(payload["name"]),
				String(payload["shard_id"]),
				String(payload["starting_city_id"]),
				appearance,
				now_ts,
				req_id
			)
			return _reply_from_service(req_id, msg_type, create_res)
		GatewayProtocol.MSG_REQUEST_JOIN_TICKET:
			var auth_jt := _require_authenticated_account(payload, now_ts)
			if not auth_jt.get("ok", false):
				return _reply_from_service(req_id, msg_type, auth_jt)
			var target_shard := String(payload["shard_id"]).strip_edges()
			var target_city := String(payload["city_id"]).strip_edges()
			var jt_res := _session_service.request_join_ticket(
				int(auth_jt["account_id"]),
				int(payload["character_id"]),
				target_shard,
				target_city,
				_config.join_ticket_ttl_sec,
				now_ts
			)
			if not jt_res.get("ok", false):
				return _reply_from_service(req_id, msg_type, jt_res)
			var endpoint := _city_registry.get_public_city_endpoint(target_shard, target_city)
			var client_ticket_data := {
				"join_ticket": String(jt_res["join_ticket"]),
				"character_id": int(jt_res["character_id"]),
				"shard_id": target_shard,
				"city_id": target_city,
				"city_host": String(endpoint.get("city_host", "")),
				"city_port": int(endpoint.get("city_port", 0)),
				"expires_at": int(jt_res["expires_at"])
			}
			return GatewayProtocol.make_response(req_id, msg_type, true, client_ticket_data)
		GatewayProtocol.MSG_CLAIM_JOIN_TICKET:
			var claim_shard := String(payload["shard_id"]).strip_edges()
			var claim_city := String(payload["city_id"]).strip_edges()
			var peer_check := _city_registry.verify_city_peer(claim_shard, claim_city, peer_id, now_ts)
			if not peer_check.get("ok", false):
				return _reply_from_service(req_id, msg_type, peer_check)
			var claim_res := _session_service.claim_join_ticket(
				String(payload["join_ticket"]),
				claim_shard,
				claim_city,
				_config.session_lease_ttl_sec,
				now_ts
			)
			return _reply_from_service(req_id, msg_type, claim_res)
		GatewayProtocol.MSG_RENEW_LEASE:
			var renew_shard := String(request["shard_id"]).strip_edges()
			var renew_city := String(request["city_id"]).strip_edges()
			var renew_peer := _city_registry.verify_city_peer(renew_shard, renew_city, peer_id, now_ts)
			if not renew_peer.get("ok", false):
				return _reply_from_service(req_id, msg_type, renew_peer)
			var renew_res := _session_service.renew_heartbeat(
				String(payload["lease_id"]),
				renew_shard,
				renew_city,
				_config.session_lease_ttl_sec,
				now_ts
			)
			return _reply_from_service(req_id, msg_type, renew_res)
		GatewayProtocol.MSG_COMMIT_STATE:
			var cp_shard := String(request["shard_id"]).strip_edges()
			var cp_city := String(payload["city_id"]).strip_edges()
			var cp_peer := _city_registry.verify_city_peer(cp_shard, cp_city, peer_id, now_ts)
			if not cp_peer.get("ok", false):
				return _reply_from_service(req_id, msg_type, cp_peer)
			var cp_res := _character_service.commit_character_checkpoint(
				int(payload["character_id"]),
				String(payload["lease_id"]),
				cp_city,
				payload["patch"] as Dictionary,
				now_ts,
				req_id
			)
			return _reply_from_service(req_id, msg_type, cp_res)
		GatewayProtocol.MSG_BEGIN_CITY_TRANSFER:
			var xfer_shard := String(request["shard_id"]).strip_edges()
			var xfer_from := String(payload["from_city_id"]).strip_edges()
			var xfer_to := String(payload["to_city_id"]).strip_edges()
			var xfer_peer := _city_registry.verify_city_peer(xfer_shard, xfer_from, peer_id, now_ts)
			if not xfer_peer.get("ok", false):
				return _reply_from_service(req_id, msg_type, xfer_peer)
			var xfer_patch: Dictionary = (payload.get("checkpoint_patch", {}) as Dictionary) if typeof(payload.get("checkpoint_patch", {})) == TYPE_DICTIONARY else {}
			var xfer_res := _session_service.begin_intra_shard_city_transfer(
				int(payload["character_id"]),
				String(payload["lease_id"]),
				xfer_from,
				xfer_to,
				xfer_patch,
				_config.join_ticket_ttl_sec,
				now_ts,
				req_id,
				xfer_shard
			)
			if not xfer_res.get("ok", false):
				return _reply_from_service(req_id, msg_type, xfer_res)
			var dest_endpoint := _city_registry.get_public_city_endpoint(xfer_shard, xfer_to)
			if dest_endpoint.is_empty():
				_session_service.abort_intra_shard_city_transfer(
					int(payload["character_id"]),
					String(xfer_res["lease_id"]),
					xfer_from,
					xfer_shard,
					now_ts,
					_config.session_lease_ttl_sec
				)
				return GatewayProtocol.make_error_response(
					req_id,
					msg_type,
					"ERR_CITY_UNAVAILABLE",
					"Destination city node %s/%s became unavailable." % [xfer_shard, xfer_to]
				)
			var resp_data := {
				"transfer_ticket": String(xfer_res.get("transfer_ticket", xfer_res["join_ticket"])),
				"join_ticket": String(xfer_res["join_ticket"]),
				"lease_id": String(xfer_res["lease_id"]),
				"character_id": int(payload["character_id"]),
				"shard_id": xfer_shard,
				"from_city_id": xfer_from,
				"to_city_id": xfer_to,
				"destination_host": String(dest_endpoint["city_host"]),
				"destination_port": int(dest_endpoint["city_port"]),
				"expires_at": int(xfer_res["expires_at"])
			}
			if xfer_res.get("idempotent_replay", false):
				resp_data["idempotent_replay"] = true
			return GatewayProtocol.make_response(req_id, msg_type, true, resp_data)
		GatewayProtocol.MSG_ABORT_CITY_TRANSFER:
			var ab_shard := String(request["shard_id"]).strip_edges()
			var ab_from := String(payload["from_city_id"]).strip_edges()
			var ab_peer := _city_registry.verify_city_peer(ab_shard, ab_from, peer_id, now_ts)
			if not ab_peer.get("ok", false):
				return _reply_from_service(req_id, msg_type, ab_peer)
			var ab_res := _session_service.abort_intra_shard_city_transfer(
				int(payload["character_id"]),
				String(payload["lease_id"]),
				ab_from,
				ab_shard,
				now_ts,
				_config.session_lease_ttl_sec
			)
			return _reply_from_service(req_id, msg_type, ab_res)
		GatewayProtocol.MSG_RECOVER_TRANSFER:
			var auth_rec := _require_authenticated_account(payload, now_ts)
			if not auth_rec.get("ok", false):
				return _reply_from_service(req_id, msg_type, auth_rec)
			var rec_res := _session_service.recover_stranded_transfer(
				int(auth_rec["account_id"]),
				int(payload["character_id"]),
				now_ts
			)
			return _reply_from_service(req_id, msg_type, rec_res)
		GatewayProtocol.MSG_RELEASE_LEASE:
			var rel_shard := String(request["shard_id"]).strip_edges()
			var rel_city := String(request["city_id"]).strip_edges()
			var rel_peer := _city_registry.verify_city_peer(rel_shard, rel_city, peer_id, now_ts)
			if not rel_peer.get("ok", false):
				return _reply_from_service(req_id, msg_type, rel_peer)
			var rel_patch: Dictionary = (payload.get("checkpoint_patch", {}) as Dictionary) if typeof(payload.get("checkpoint_patch", {})) == TYPE_DICTIONARY else {}
			var rel_res := _session_service.release_lease(
				int(payload["character_id"]),
				String(payload["lease_id"]),
				rel_patch,
				now_ts,
				req_id,
				rel_shard,
				rel_city
			)
			return _reply_from_service(req_id, msg_type, rel_res)
		_:
			return GatewayProtocol.make_error_response(
				req_id,
				msg_type,
				"ERR_NOT_ENABLED_IN_STAGE",
				"Message '%s' is reserved for subsequent Stage 3 checkpoints." % msg_type
			)
