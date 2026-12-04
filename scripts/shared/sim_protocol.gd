class_name SimProtocol
extends RefCounted
## Versioned binary + control protocol for Milestone 4 real-time city movement & AOI replication.
##
## Security caveat (Phase 3 development scope):
## `sim_token` is a single-use bearer credential tying an ENet peer to an already-authenticated
## City TCP session; it is NOT network payload encryption. Localhost / dev LAN traffic uses raw
## ENet UDP & TCP. Production deployments must wrap both City TCP and ENet UDP inside TLS / DTLS.

const PROTOCOL_VERSION: int = 1

# Simulation cadence & timeouts
const SIM_TICK_HZ: int = 30
const SIM_TICK_DT: float = 1.0 / 30.0
const SNAPSHOT_HZ: int = 20
const ENET_AUTH_TIMEOUT_MS: int = 5000
const SIM_TOKEN_TTL_SEC: int = 20
const UDP_RECONNECT_GRACE_SEC: int = 10
const GATEWAY_RECONNECT_MAX_WAIT_SEC: int = 15

# Bandwidth, MTU, and AOI safety bounds
const MAX_ENET_PACKET_BYTES: int = 1150
const MAX_INPUT_PACKET_BYTES: int = 128
const MAX_ROSTER_CHUNK_BYTES: int = 1100
const MAX_PLAYERS_PER_SNAPSHOT_CHUNK: int = 32
const MAX_VISIBLE_REPLICATED_PLAYERS: int = 48
const AOI_CELL_SIZE_M: float = 20.0
const AOI_ENTER_RADIUS_M: float = 65.0
const AOI_EXIT_RADIUS_M: float = 75.0

# Input validation, anti-flood & timeout limits
const INPUT_RATE_LIMIT_PER_SEC: int = 45
const INPUT_FLOOD_KICK_PER_SEC: int = 90
const MAX_QUEUED_INPUTS: int = 8
const MAX_MALFORMED_STRIKES: int = 10
const MALFORMED_WINDOW_MS: int = 5000
const NEUTRAL_INPUT_TIMEOUT_MS: int = 250
const MAX_SEQ_JUMP: int = 120

# ENet channels
const CH_CONTROL: int = 0
const CH_INPUT: int = 1
const CH_SNAPSHOT: int = 2
const CHANNEL_COUNT: int = 3

# Packet opcodes
const OP_AUTH_SIM: int = 1
const OP_AUTH_SIM_OK: int = 2
const OP_AUTH_SIM_ERR: int = 3
const OP_PEER_ROSTER_ADD: int = 4
const OP_PEER_ROSTER_REMOVE: int = 5
const OP_SIM_STATUS: int = 6
const OP_INPUT_CMD: int = 10
const OP_SNAPSHOT_CHUNK: int = 20

# Input button bitmask
const BTN_SPRINT: int = 1 << 0
const BTN_JUMP: int = 1 << 1
const BTN_ALLOWED_MASK: int = BTN_SPRINT | BTN_JUMP

# Snapshot / player state bitflags
const STATE_GROUNDED: int = 1 << 0
const STATE_SPRINTING: int = 1 << 1
const STATE_AIRBORNE: int = 1 << 2
const SNAP_FLAG_PAUSED_GATEWAY_SYNC: int = 1 << 0
const SNAP_FLAG_SELF_INCLUDED: int = 1 << 1

const INPUT_PACKET_FIXED_BYTES: int = 21
const SNAPSHOT_HEADER_FIXED_BYTES: int = 40
const PLAYER_ENTRY_FIXED_BYTES: int = 25
const SIM_TOKEN_BYTES: int = 32


static func generate_sim_token() -> String:
	return Crypto.new().generate_random_bytes(SIM_TOKEN_BYTES).hex_encode()


static func hash_sim_token(raw_token: String) -> String:
	return raw_token.strip_edges().sha256_text()


static func allocate_opaque_entity_id(used_ids: Dictionary, disallowed_id: int = 0) -> int:
	## Issues an opaque 31-bit runtime entity ID guaranteed non-zero, >= 100000, and distinct from DB IDs.
	var crypto := Crypto.new()
	for _attempt: int in range(64):
		var raw := crypto.generate_random_bytes(4)
		var candidate := int(raw.decode_u32(0) & 0x7FFFFFFF)
		if candidate < 100000:
			candidate += 100000
		if candidate != disallowed_id and not used_ids.has(candidate):
			return candidate
	var fallback := 100000
	while used_ids.has(fallback) or fallback == disallowed_id:
		fallback += 1
	return fallback


static func is_seq_newer(candidate: int, reference: int) -> bool:
	## Unsigned 32-bit wrap-safe comparison: true if candidate strictly follows reference in half-space.
	if candidate == reference:
		return false
	var diff := (candidate - reference) & 0xFFFFFFFF
	return diff > 0 and diff < 0x80000000


static func seq_distance(newer_seq: int, older_seq: int) -> int:
	return (newer_seq - older_seq) & 0xFFFFFFFF


static func is_finite_f(v: float) -> bool:
	return not is_nan(v) and not is_inf(v)


static func is_finite_vec3(v: Vector3) -> bool:
	return is_finite_f(v.x) and is_finite_f(v.y) and is_finite_f(v.z)


static func encode_control(opcode: int, payload: Dictionary) -> PackedByteArray:
	var json_bytes := JSON.stringify(payload).to_utf8_buffer()
	var buf := StreamPeerBuffer.new()
	buf.big_endian = false
	buf.put_u8(PROTOCOL_VERSION)
	buf.put_u8(opcode)
	buf.put_data(json_bytes)
	return buf.data_array


static func decode_control(packet: PackedByteArray) -> Dictionary:
	if packet.size() < 2 or packet.size() > MAX_ENET_PACKET_BYTES:
		return {"ok": false, "code": "ERR_MALFORMED_PACKET", "error": "Control packet length out of bounds."}
	var ver := int(packet[0])
	if ver != PROTOCOL_VERSION:
		return {"ok": false, "code": "ERR_PROTOCOL_VERSION", "error": "Unsupported SimProtocol version %d." % ver}
	var opcode := int(packet[1])
	var json_slice := packet.slice(2)
	var text := json_slice.get_string_from_utf8()
	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		return {"ok": false, "code": "ERR_MALFORMED_PACKET", "error": "Control payload must be valid JSON object."}
	return {"ok": true, "opcode": opcode, "payload": parsed as Dictionary}


static func split_roster_add_batches(entries: Array) -> Array[PackedByteArray]:
	## Splits AOI PEER_ROSTER_ADD entries into reliable control packets strictly <= MAX_ROSTER_CHUNK_BYTES.
	var packets: Array[PackedByteArray] = []
	var cur_batch: Array = []
	for entry_var: Variant in entries:
		if typeof(entry_var) != TYPE_DICTIONARY:
			continue
		var entry: Dictionary = entry_var as Dictionary
		var sanitized := {
			"entity_id": int(entry.get("entity_id", 0)),
			"name": String(entry.get("name", "Citizen")).left(32),
			"pos": [
				float(entry.get("pos_x", 0.0)),
				float(entry.get("pos_y", 0.5)),
				float(entry.get("pos_z", 0.0))
			],
			"yaw": float(entry.get("yaw", 0.0))
		}
		var candidate_batch := cur_batch.duplicate()
		candidate_batch.append(sanitized)
		var encoded := encode_control(OP_PEER_ROSTER_ADD, {"peers": candidate_batch})
		if encoded.size() > MAX_ROSTER_CHUNK_BYTES and not cur_batch.is_empty():
			packets.append(encode_control(OP_PEER_ROSTER_ADD, {"peers": cur_batch}))
			cur_batch = [sanitized]
		else:
			cur_batch = candidate_batch
	if not cur_batch.is_empty():
		var final_pkt := encode_control(OP_PEER_ROSTER_ADD, {"peers": cur_batch})
		if final_pkt.size() <= MAX_ENET_PACKET_BYTES:
			packets.append(final_pkt)
	return packets


static func split_roster_remove_batches(entity_ids: Array) -> Array[PackedByteArray]:
	var packets: Array[PackedByteArray] = []
	var cur_ids: Array[int] = []
	for id_var: Variant in entity_ids:
		var eid := int(id_var)
		if eid <= 0:
			continue
		var candidate := cur_ids.duplicate()
		candidate.append(eid)
		var encoded := encode_control(OP_PEER_ROSTER_REMOVE, {"entity_ids": candidate})
		if encoded.size() > MAX_ROSTER_CHUNK_BYTES and not cur_ids.is_empty():
			packets.append(encode_control(OP_PEER_ROSTER_REMOVE, {"entity_ids": cur_ids}))
			cur_ids = [eid]
		else:
			cur_ids = candidate
	if not cur_ids.is_empty():
		packets.append(encode_control(OP_PEER_ROSTER_REMOVE, {"entity_ids": cur_ids}))
	return packets


static func encode_input_cmd(seq: int, move_axes: Vector2, cam_yaw: float, buttons: int) -> PackedByteArray:
	var clamped_move := move_axes
	if clamped_move.length() > 1.0:
		clamped_move = clamped_move.normalized()
	var buf := StreamPeerBuffer.new()
	buf.big_endian = false
	buf.put_u8(PROTOCOL_VERSION)
	buf.put_u8(OP_INPUT_CMD)
	buf.put_u32(seq & 0xFFFFFFFF)
	buf.put_float(clamped_move.x)
	buf.put_float(clamped_move.y)
	buf.put_float(wrapf(cam_yaw, -PI, PI))
	buf.put_u8(buttons & BTN_ALLOWED_MASK)
	buf.put_u16(0)
	return buf.data_array


static func decode_input_cmd(packet: PackedByteArray) -> Dictionary:
	if packet.size() != INPUT_PACKET_FIXED_BYTES:
		return {"ok": false, "code": "ERR_MALFORMED_INPUT", "error": "Input packet size must equal %d bytes." % INPUT_PACKET_FIXED_BYTES}
	var buf := StreamPeerBuffer.new()
	buf.big_endian = false
	buf.data_array = packet
	var ver := buf.get_u8()
	var op := buf.get_u8()
	if ver != PROTOCOL_VERSION or op != OP_INPUT_CMD:
		return {"ok": false, "code": "ERR_MALFORMED_INPUT", "error": "Invalid input header."}
	var seq := int(buf.get_u32())
	var mx := buf.get_float()
	var my := buf.get_float()
	var yaw := buf.get_float()
	var buttons := buf.get_u8()
	var reserved := buf.get_u16()
	if reserved != 0 or (buttons & (~BTN_ALLOWED_MASK)) != 0:
		return {"ok": false, "code": "ERR_MALFORMED_INPUT", "error": "Invalid input button flags or reserved field."}
	if not is_finite_f(mx) or not is_finite_f(my) or not is_finite_f(yaw):
		return {"ok": false, "code": "ERR_NONFINITE_INPUT", "error": "Input floats must be finite."}
	var move_axes := Vector2(mx, my)
	if move_axes.length() > 1.0:
		move_axes = move_axes.normalized()
	return {
		"ok": true,
		"seq": seq,
		"move_axes": move_axes,
		"cam_yaw": wrapf(yaw, -PI, PI),
		"buttons": buttons
	}


static func _write_entity_state(buf: StreamPeerBuffer, st: Dictionary) -> void:
	var eid := int(st.get("entity_id", 0))
	var pos: Vector3 = st.get("pos", Vector3.ZERO)
	var vel: Vector3 = st.get("vel", Vector3.ZERO)
	var yaw := wrapf(float(st.get("yaw", 0.0)), -PI, PI)
	var flags := int(st.get("flags", 0)) & 0xFF

	buf.put_u32(eid & 0xFFFFFFFF)
	buf.put_float(pos.x)
	buf.put_float(pos.y)
	buf.put_float(pos.z)
	buf.put_16(clampi(int(roundf(vel.x * 100.0)), -32767, 32767))
	buf.put_16(clampi(int(roundf(vel.y * 100.0)), -32767, 32767))
	buf.put_16(clampi(int(roundf(vel.z * 100.0)), -32767, 32767))
	var yaw_norm := clampf((yaw + PI) / TAU, 0.0, 1.0)
	buf.put_u16(clampi(int(roundf(yaw_norm * 65535.0)), 0, 65535))
	buf.put_u8(flags)


static func _read_entity_state(buf: StreamPeerBuffer) -> Dictionary:
	var eid := int(buf.get_u32())
	var px := buf.get_float()
	var py := buf.get_float()
	var pz := buf.get_float()
	if not is_finite_f(px) or not is_finite_f(py) or not is_finite_f(pz):
		return {"ok": false}
	var vx := float(buf.get_16()) * 0.01
	var vy := float(buf.get_16()) * 0.01
	var vz := float(buf.get_16()) * 0.01
	var yaw_q := float(buf.get_u16())
	var yaw := wrapf((yaw_q / 65535.0) * TAU - PI, -PI, PI)
	var flags := buf.get_u8()
	return {
		"ok": true,
		"entity_id": eid,
		"pos": Vector3(px, py, pz),
		"vel": Vector3(vx, vy, vz),
		"yaw": yaw,
		"flags": flags
	}


static func build_snapshot_chunks(
	server_tick: int,
	ack_seq: int,
	paused: bool,
	self_state: Dictionary,
	remote_states: Array
) -> Array[PackedByteArray]:
	## Builds independently-usable snapshot chunks strictly <= MAX_ENET_PACKET_BYTES.
	## Every chunk repeats ack_seq + authoritative self_state so chunk loss never stalls local reconciliation.
	var max_remotes := mini(remote_states.size(), MAX_VISIBLE_REPLICATED_PLAYERS)
	var capped_remotes: Array = remote_states.slice(0, max_remotes)

	var per_chunk := MAX_PLAYERS_PER_SNAPSHOT_CHUNK
	var total_chunks := maxi(1, int(ceil(float(max_remotes) / float(per_chunk))))
	var chunks: Array[PackedByteArray] = []
	var snap_flags := (SNAP_FLAG_PAUSED_GATEWAY_SYNC if paused else 0) | SNAP_FLAG_SELF_INCLUDED

	for chunk_idx: int in range(total_chunks):
		var start_i := chunk_idx * per_chunk
		var end_i := mini(start_i + per_chunk, max_remotes)
		var count := end_i - start_i
		var buf := StreamPeerBuffer.new()
		buf.big_endian = false
		buf.put_u8(PROTOCOL_VERSION)
		buf.put_u8(OP_SNAPSHOT_CHUNK)
		buf.put_u32(server_tick & 0xFFFFFFFF)
		buf.put_u32(ack_seq & 0xFFFFFFFF)
		buf.put_u8(chunk_idx & 0xFF)
		buf.put_u8(total_chunks & 0xFF)
		buf.put_u8(snap_flags & 0xFF)
		buf.put_u8(1) # self_present
		buf.put_u8(count & 0xFF)
		_write_entity_state(buf, self_state)
		for idx: int in range(start_i, end_i):
			_write_entity_state(buf, capped_remotes[idx] as Dictionary)
		chunks.append(buf.data_array)
	return chunks


static func decode_snapshot_chunk(packet: PackedByteArray) -> Dictionary:
	if packet.size() < SNAPSHOT_HEADER_FIXED_BYTES or packet.size() > MAX_ENET_PACKET_BYTES:
		return {"ok": false, "code": "ERR_MALFORMED_SNAPSHOT", "error": "Snapshot chunk length out of bounds."}
	var buf := StreamPeerBuffer.new()
	buf.big_endian = false
	buf.data_array = packet
	var ver := buf.get_u8()
	var op := buf.get_u8()
	if ver != PROTOCOL_VERSION or op != OP_SNAPSHOT_CHUNK:
		return {"ok": false, "code": "ERR_MALFORMED_SNAPSHOT", "error": "Invalid snapshot header."}
	var server_tick := int(buf.get_u32())
	var ack_seq := int(buf.get_u32())
	var chunk_idx := buf.get_u8()
	var chunk_count := buf.get_u8()
	var snap_flags := buf.get_u8()
	var self_present := buf.get_u8()
	var remote_count := buf.get_u8()

	if self_present != 1 or chunk_count < 1 or chunk_idx >= chunk_count or remote_count > MAX_PLAYERS_PER_SNAPSHOT_CHUNK:
		return {"ok": false, "code": "ERR_MALFORMED_SNAPSHOT", "error": "Malformed chunk metadata."}

	var expected_size := SNAPSHOT_HEADER_FIXED_BYTES + remote_count * PLAYER_ENTRY_FIXED_BYTES
	if packet.size() != expected_size:
		return {"ok": false, "code": "ERR_MALFORMED_SNAPSHOT", "error": "Snapshot chunk byte size mismatch."}

	var self_state := _read_entity_state(buf)
	if not self_state.get("ok", false):
		return {"ok": false, "code": "ERR_MALFORMED_SNAPSHOT", "error": "Non-finite self pose in snapshot."}

	var remotes: Array[Dictionary] = []
	for _i: int in range(remote_count):
		var ent := _read_entity_state(buf)
		if not ent.get("ok", false):
			return {"ok": false, "code": "ERR_MALFORMED_SNAPSHOT", "error": "Non-finite remote pose in snapshot."}
		remotes.append(ent)

	return {
		"ok": true,
		"server_tick": server_tick,
		"ack_seq": ack_seq,
		"chunk_index": chunk_idx,
		"chunk_count": chunk_count,
		"paused": (snap_flags & SNAP_FLAG_PAUSED_GATEWAY_SYNC) != 0,
		"self_state": self_state,
		"remotes": remotes
	}
