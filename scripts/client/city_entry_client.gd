class_name CityEntryClient
extends RefCounted
## Client-side TCP connector used to present a Gateway join_ticket to a City node and receive spawn state.
## Holds zero SQLite dependencies and zero internal city secrets.

var _peer: StreamPeerTCP = null
var _recv_buffer: PackedByteArray = PackedByteArray()
var _timeout_ms: int = 2000
var _pump_callback: Callable = Callable()


func set_pump_callback(pump: Callable) -> void:
	_pump_callback = pump


func connect_to_city(host: String, port: int, timeout_ms: int = 2000) -> Dictionary:
	disconnect_from_city()
	_timeout_ms = maxi(100, timeout_ms)

	var peer := StreamPeerTCP.new()
	var err := peer.connect_to_host(host.strip_edges(), port)
	if err != OK:
		return {"ok": false, "code": "ERR_CONNECT_FAILED", "error": "City TCP connect failed (err=%d)." % err}

	var deadline := Time.get_ticks_msec() + _timeout_ms
	while Time.get_ticks_msec() < deadline:
		if _pump_callback.is_valid():
			_pump_callback.call()
		peer.poll()
		var st := peer.get_status()
		if st == StreamPeerTCP.STATUS_CONNECTED:
			peer.set_no_delay(true)
			_peer = peer
			_recv_buffer = PackedByteArray()
			return {"ok": true}
		if st == StreamPeerTCP.STATUS_ERROR or st == StreamPeerTCP.STATUS_NONE:
			return {"ok": false, "code": "ERR_CONNECT_FAILED", "error": "City connection failed (status=%d)." % st}
		OS.delay_msec(2)

	peer.disconnect_from_host()
	return {"ok": false, "code": "ERR_CONNECT_TIMEOUT", "error": "Timed out connecting to city node."}


func disconnect_from_city() -> void:
	if _peer != null:
		_peer.disconnect_from_host()
		_peer = null
	_recv_buffer = PackedByteArray()


func is_connected_to_city() -> bool:
	if _peer == null:
		return false
	_peer.poll()
	return _peer.get_status() == StreamPeerTCP.STATUS_CONNECTED


func enter_city(join_ticket: String, extra_tamper_fields: Dictionary = {}) -> Dictionary:
	var req := CityEntryProtocol.make_enter_request(join_ticket, extra_tamper_fields)
	return _send_and_wait(req)


func leave_city(character_id: int) -> Dictionary:
	var req := CityEntryProtocol.make_leave_request(character_id)
	return _send_and_wait(req)


func transfer_city(character_id: int, to_city_id: String, extra_tamper_fields: Dictionary = {}, request_id: String = "") -> Dictionary:
	var req := CityEntryProtocol.make_transfer_request(character_id, to_city_id, extra_tamper_fields, request_id)
	return _send_and_wait(req)


func abort_transfer(character_id: int, request_id: String = "") -> Dictionary:
	var req := CityEntryProtocol.make_abort_transfer_request(character_id, request_id)
	return _send_and_wait(req)


func refresh_sim_token(character_id: int, request_id: String = "") -> Dictionary:
	var req := CityEntryProtocol.make_refresh_sim_token_request(character_id, request_id)
	return _send_and_wait(req)


func _send_and_wait(req: Dictionary) -> Dictionary:
	var req_id := String(req.get("request_id", ""))
	var msg_type := String(req.get("message_type", ""))
	if not is_connected_to_city():
		return CityEntryProtocol.make_response(req_id, msg_type, false, {}, "ERR_CITY_DISCONNECTED", "Not connected to city.")

	var send_err := GatewayTcpCodec.send_envelope(_peer, req)
	if send_err != OK:
		disconnect_from_city()
		return CityEntryProtocol.make_response(req_id, msg_type, false, {}, "ERR_CITY_DISCONNECTED", "Failed sending city request.")

	var deadline := Time.get_ticks_msec() + _timeout_ms
	while Time.get_ticks_msec() < deadline:
		if _pump_callback.is_valid():
			_pump_callback.call()
		var drain := GatewayTcpCodec.drain_incoming_envelopes(_peer, _recv_buffer)
		_recv_buffer = drain["buffer"]
		var envs: Array = drain["envelopes"]
		for resp_var: Variant in envs:
			var resp: Dictionary = resp_var as Dictionary
			if String(resp.get("request_id", "")) == req_id:
				return resp
		if drain.get("disconnected", false):
			disconnect_from_city()
			return CityEntryProtocol.make_response(req_id, msg_type, false, {}, "ERR_CITY_DISCONNECTED", "City node closed connection.")
		OS.delay_msec(2)

	return CityEntryProtocol.make_response(req_id, msg_type, false, {}, "ERR_CITY_TIMEOUT", "Timed out waiting for city response.")
