class_name GatewayTcpClient
extends GatewayClientInterface
## Shared length-prefixed JSON over StreamPeerTCP client transport for Gateway communication.
## Used by both player lobby clients and city simulation nodes (zero SQLite dependencies).

var _host: String = ""
var _port: int = 0
var _peer: StreamPeerTCP = null
var _recv_buffer: PackedByteArray = PackedByteArray()
var _timeout_ms: int = 2000
var _pump_callback: Callable = Callable()


func set_pump_callback(pump: Callable) -> void:
	## Optional callback invoked during synchronous wait loops (for in-process Gateway tests).
	_pump_callback = pump


func connect_to_gateway(host: String, port: int, timeout_ms: int = 2000) -> Dictionary:
	disconnect_from_gateway()
	_host = host.strip_edges()
	_port = port
	_timeout_ms = maxi(100, timeout_ms)

	var peer := StreamPeerTCP.new()
	var err := peer.connect_to_host(_host, _port)
	if err != OK:
		return {"ok": false, "code": "ERR_CONNECT_FAILED", "error": "TCP connect_to_host failed (err=%d)." % err}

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
			return {"ok": false, "code": "ERR_CONNECT_FAILED", "error": "Gateway connection failed (status=%d)." % st}
		OS.delay_msec(2)

	peer.disconnect_from_host()
	return {"ok": false, "code": "ERR_CONNECT_TIMEOUT", "error": "Timed out connecting to Gateway at %s:%d." % [_host, _port]}


func disconnect_from_gateway() -> void:
	if _peer != null:
		_peer.disconnect_from_host()
		_peer = null
	_recv_buffer = PackedByteArray()


func is_gateway_connected() -> bool:
	if _peer == null:
		return false
	_peer.poll()
	return _peer.get_status() == StreamPeerTCP.STATUS_CONNECTED


func _dispatch(request: Dictionary) -> Dictionary:
	var req_id := String(request.get("request_id", ""))
	var msg_type := String(request.get("message_type", ""))
	if not is_gateway_connected():
		return GatewayProtocol.make_error_response(req_id, msg_type, "ERR_GATEWAY_DISCONNECTED", "Not connected to Gateway.")

	var send_err := GatewayTcpCodec.send_envelope(_peer, request)
	if send_err != OK:
		disconnect_from_gateway()
		return GatewayProtocol.make_error_response(req_id, msg_type, "ERR_GATEWAY_DISCONNECTED", "Failed sending request (err=%d)." % send_err)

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
			disconnect_from_gateway()
			return GatewayProtocol.make_error_response(req_id, msg_type, "ERR_GATEWAY_DISCONNECTED", "Gateway closed the connection.")
		OS.delay_msec(2)

	return GatewayProtocol.make_error_response(req_id, msg_type, "ERR_GATEWAY_TIMEOUT", "Timed out waiting for Gateway response to '%s'." % msg_type)
