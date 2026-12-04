class_name GatewayTcpCodec
extends RefCounted
## Length-prefixed UTF-8 JSON frame codec for City <-> Gateway TCP communication.

const MAX_FRAME_BYTES := 1048576 # 1 MiB safety limit


static func encode_frame(envelope: Dictionary) -> PackedByteArray:
	var payload := GatewayProtocol.encode_json(envelope)
	var header := PackedByteArray()
	header.resize(4)
	header.encode_u32(0, payload.size())
	var frame := PackedByteArray()
	frame.append_array(header)
	frame.append_array(payload)
	return frame


static func send_envelope(peer: StreamPeerTCP, envelope: Dictionary) -> int:
	if peer == null:
		return ERR_INVALID_PARAMETER
	peer.poll()
	if peer.get_status() != StreamPeerTCP.STATUS_CONNECTED:
		return ERR_CONNECTION_ERROR
	var frame := encode_frame(envelope)
	if frame.size() - 4 > MAX_FRAME_BYTES:
		return ERR_OUT_OF_MEMORY
	return peer.put_data(frame)


static func drain_incoming_envelopes(peer: StreamPeerTCP, recv_buffer: PackedByteArray) -> Dictionary:
	if peer == null:
		return {"ok": false, "disconnected": true, "envelopes": [], "buffer": recv_buffer}

	peer.poll()
	var status := peer.get_status()
	if status == StreamPeerTCP.STATUS_NONE or status == StreamPeerTCP.STATUS_ERROR:
		return {"ok": false, "disconnected": true, "envelopes": [], "buffer": recv_buffer}

	var avail := peer.get_available_bytes()
	if avail > 0:
		var chunk_res := peer.get_data(avail)
		if int(chunk_res[0]) != OK:
			return {"ok": false, "disconnected": true, "error": "TCP read failed.", "envelopes": [], "buffer": recv_buffer}
		var chunk_bytes: PackedByteArray = chunk_res[1]
		recv_buffer.append_array(chunk_bytes)

	var envelopes: Array[Dictionary] = []
	while recv_buffer.size() >= 4:
		var frame_len := int(recv_buffer.decode_u32(0))
		if frame_len <= 0 or frame_len > MAX_FRAME_BYTES:
			return {
				"ok": false,
				"disconnected": true,
				"error": "Invalid frame length %d." % frame_len,
				"envelopes": envelopes,
				"buffer": PackedByteArray()
			}
		if recv_buffer.size() < 4 + frame_len:
			break
		var body := recv_buffer.slice(4, 4 + frame_len)
		recv_buffer = recv_buffer.slice(4 + frame_len)
		var dec := GatewayProtocol.decode_json(body)
		if not dec.get("ok", false):
			return {
				"ok": false,
				"disconnected": true,
				"error": String(dec.get("error", "Invalid JSON frame.")),
				"envelopes": envelopes,
				"buffer": recv_buffer
			}
		envelopes.append(dec["envelope"] as Dictionary)

	return {"ok": true, "disconnected": false, "envelopes": envelopes, "buffer": recv_buffer}
