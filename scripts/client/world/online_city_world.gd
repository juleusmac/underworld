class_name OnlineCityWorld
extends Control
## Online-only 3D city runtime shell hosted by ClientApp (main.tscn -> Screen.CITY_WORLD).
## Instantiates Oakland visuals & collision, drives local Player prediction + ENet replication,
## renders nearby RemotePlayerProxy actors, and safely handles disconnects & Lease-releasing leaves.

signal left_city(status_message: String)
signal logged_out(status_message: String)

const SCENE_OAKLAND_WORLD := preload("res://scenes/world/oakland/oakland_world.tscn")
const SCENE_PLAYER := preload("res://scenes/player/player.tscn")

var _coordinator: ClientSessionCoordinator = null
var _world_container: Node3D = null
var _local_player: PlayerController = null
var _remote_root: Node3D = null
var _remote_proxies: Dictionary = {} # opaque entity_id (int) -> RemotePlayerProxy

var _header_label: Label = null
var _status_label: Label = null
var _leave_button: Button = null
var _logout_button: Button = null

var _spawn_payload: Dictionary = {}
var _local_entity_id: int = 0
var _reconnecting_udp: bool = false
var _next_udp_retry_ms: int = 0
var _leaving_in_progress: bool = false

var _road_network: OaklandRoadNetwork = null
var _road_streamer: OaklandRoadStreamer = null
var _road_visual_builder: OaklandRoadVisualBuilder = null
var _road_collision_builder: OaklandRoadCollisionBuilder = null
var _m2_chunks_root: Node3D = null
var _m2_chunk_nodes: Dictionary = {} # key "bx,bz" -> Node3D


func _ready() -> void:
	theme = UnderworldTheme.build_theme()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	_world_container = get_node_or_null("WorldContainer") as Node3D
	if _world_container == null:
		_world_container = Node3D.new()
		_world_container.name = "WorldContainer"
		add_child(_world_container)

	_build_hud()


func _build_hud() -> void:
	var existing := get_node_or_null("HudLayer") as CanvasLayer
	if existing != null:
		_header_label = existing.get_node_or_null("%HeaderLabel") as Label
		_status_label = existing.get_node_or_null("%StatusLabel") as Label
		_leave_button = existing.get_node_or_null("%LeaveButton") as Button
		_logout_button = existing.get_node_or_null("%LogoutButton") as Button
		if _leave_button != null:
			_leave_button.pressed.connect(_on_leave_pressed)
		if _logout_button != null:
			_logout_button.pressed.connect(_on_logout_pressed)
		return

	var hud := CanvasLayer.new()
	hud.name = "HudLayer"
	add_child(hud)

	var top_bar := PanelContainer.new()
	top_bar.name = "TopStatusCard"
	top_bar.position = Vector2(14, 14)
	hud.add_child(top_bar)

	var hbox := HBoxContainer.new()
	hbox.name = "Row"
	hbox.add_theme_constant_override("separation", 14)
	top_bar.add_child(hbox)

	var info_vbox := VBoxContainer.new()
	info_vbox.name = "InfoCol"
	hbox.add_child(info_vbox)

	_header_label = Label.new()
	_header_label.name = "HeaderLabel"
	_header_label.text = "1929 GAME ST. — Online Oakland Session"
	info_vbox.add_child(_header_label)

	_status_label = Label.new()
	_status_label.name = "StatusLabel"
	_status_label.text = "Connecting simulation..."
	info_vbox.add_child(_status_label)

	_leave_button = Button.new()
	_leave_button.name = "LeaveButton"
	_leave_button.text = "Return to Lobby"
	UnderworldTheme.style_primary_button(_leave_button)
	_leave_button.pressed.connect(_on_leave_pressed)
	hbox.add_child(_leave_button)

	_logout_button = Button.new()
	_logout_button.name = "LogoutButton"
	_logout_button.text = "Logout"
	_logout_button.pressed.connect(_on_logout_pressed)
	hbox.add_child(_logout_button)


func set_coordinator(coordinator: ClientSessionCoordinator) -> void:
	_coordinator = coordinator


func enter_online_world(spawn_payload: Dictionary) -> void:
	_spawn_payload = spawn_payload.duplicate(true)
	_clear_world_children()

	var oak_world := SCENE_OAKLAND_WORLD.instantiate() as Node3D
	oak_world.name = "OaklandWorld"
	_world_container.add_child(oak_world)

	_setup_m2_oakland_chunks(oak_world)

	_remote_root = Node3D.new()
	_remote_root.name = "RemotePlayers"
	_world_container.add_child(_remote_root)

	var loc: Dictionary = spawn_payload.get("location", {}) as Dictionary
	var sp_dict: Dictionary = loc.get("spawn_position", {}) as Dictionary
	var initial_pos := Vector3(
		float(sp_dict.get("x", 0.0)),
		float(sp_dict.get("y", 0.5)),
		float(sp_dict.get("z", 0.0))
	)
	var initial_yaw := 0.0

	var sim_cli := _coordinator.get_sim_client() if _coordinator != null else null
	if sim_cli != null and sim_cli.is_sim_authenticated():
		_local_entity_id = sim_cli.get_local_entity_id()
		initial_pos = sim_cli.get_initial_pos()
		initial_yaw = sim_cli.get_initial_yaw()

	_local_player = SCENE_PLAYER.instantiate() as PlayerController
	_local_player.name = "LocalPlayer"
	_local_player.online_mode = true
	if _road_network != null and _road_network.is_loaded():
		var wb := _road_network.get_walkable_world_bounds()
		_local_player.set_walkable_bounds(wb["min"] as Vector3, wb["max"] as Vector3)
	_world_container.add_child(_local_player)
	_local_player.teleport_to_spawn(initial_pos, initial_yaw)
	_sync_m2_chunks(initial_pos)
	if sim_cli != null:
		_local_player.bind_online_sim(sim_cli)
		_sync_roster_and_states(sim_cli)

	_refresh_hud()


func _clear_world_children() -> void:
	_remote_proxies.clear()
	_m2_chunk_nodes.clear()
	_m2_chunks_root = null
	_road_streamer = null
	_local_player = null
	_remote_root = null
	if _world_container == null:
		return
	for ch: Node in _world_container.get_children():
		_world_container.remove_child(ch)
		ch.queue_free()


func _process(_delta: float) -> void:
	if _leaving_in_progress or _coordinator == null:
		return
	var sim_cli := _coordinator.get_sim_client()
	if sim_cli == null:
		return

	if sim_cli.is_enet_connected():
		_reconnecting_udp = false
		sim_cli.poll()
		_sync_roster_and_states(sim_cli)
		if _local_player != null:
			_local_player.set_online_paused(sim_cli.is_simulation_paused())
			if sim_cli.has_self_snapshot():
				_local_player.apply_authoritative_snapshot(sim_cli.get_latest_self_snapshot())
			_sync_m2_chunks(_local_player.global_position)
	elif not _spawn_payload.is_empty():
		_handle_udp_disconnect(sim_cli)

	_refresh_hud()


func _sync_roster_and_states(sim_cli: CitySimEnetClient) -> void:
	for add_entry: Dictionary in sim_cli.pop_roster_adds():
		var eid := int(add_entry.get("entity_id", 0))
		if eid <= 0 or eid == _local_entity_id:
			continue
		if not _remote_proxies.has(eid):
			var proxy := RemotePlayerProxy.new()
			proxy.setup(
				eid,
				String(add_entry.get("name", "Citizen")),
				add_entry.get("pos", Vector3.ZERO) as Vector3,
				float(add_entry.get("yaw", 0.0))
			)
			if _remote_root != null:
				_remote_root.add_child(proxy)
			_remote_proxies[eid] = proxy

	for rem_id: int in sim_cli.pop_roster_removes():
		if _remote_proxies.has(rem_id):
			var rp := _remote_proxies[rem_id] as RemotePlayerProxy
			_remote_proxies.erase(rem_id)
			if rp != null and is_instance_valid(rp):
				rp.queue_free()

	for st_entry: Dictionary in sim_cli.pop_remote_updates():
		var eid := int(st_entry.get("entity_id", 0))
		if _remote_proxies.has(eid):
			(_remote_proxies[eid] as RemotePlayerProxy).push_snapshot(st_entry)
		elif eid > 0 and eid != _local_entity_id and sim_cli.get_known_roster().has(eid):
			var info: Dictionary = sim_cli.get_known_roster()[eid] as Dictionary
			var proxy := RemotePlayerProxy.new()
			proxy.setup(eid, String(info.get("name", "Citizen")), st_entry.get("pos", Vector3.ZERO) as Vector3, float(st_entry.get("yaw", 0.0)))
			if _remote_root != null:
				_remote_root.add_child(proxy)
			_remote_proxies[eid] = proxy
			proxy.push_snapshot(st_entry)

	for ev: Dictionary in sim_cli.pop_status_events():
		if String(ev.get("status", "")) == "kicked":
			_handle_forced_session_end(String(ev.get("error", ev.get("reason", "Session ended by server."))))
			return


func _handle_udp_disconnect(sim_cli: CitySimEnetClient) -> void:
	if _leaving_in_progress:
		return
	if not _coordinator.get_city_entry_client().is_connected_to_city():
		_handle_forced_session_end("Lost TCP control connection to Oakland city node.")
		return
	if not _reconnecting_udp:
		_reconnecting_udp = true
		_next_udp_retry_ms = Time.get_ticks_msec() + 150
		if _local_player != null:
			_local_player.set_online_paused(true)
	if Time.get_ticks_msec() >= _next_udp_retry_ms:
		var rf := _coordinator.try_refresh_and_reconnect_sim()
		if rf.get("ok", false):
			_reconnecting_udp = false
			if _local_player != null:
				if _local_player.global_position.distance_to(sim_cli.get_initial_pos()) > 0.25:
					_local_player.global_position = sim_cli.get_initial_pos()
					_local_player.velocity = Vector3.ZERO
				_local_player.bind_online_sim(sim_cli)
				_local_player.set_online_paused(sim_cli.is_simulation_paused())
		else:
			var code := String(rf.get("code", ""))
			if code in ["ERR_CITY_DISCONNECTED", "ERR_UDP_GRACE_EXPIRED", "ERR_LEASE_EXPIRED", "ERR_CHARACTER_NOT_SPAWNED", "ERR_SIM_AUTH_INVALID"]:
				_handle_forced_session_end(String(rf.get("error", "Simulation reconnection failed.")))
			else:
				_next_udp_retry_ms = Time.get_ticks_msec() + 500


func _handle_forced_session_end(reason: String) -> void:
	if _leaving_in_progress:
		return
	_leaving_in_progress = true
	if _coordinator != null:
		_coordinator.leave_active_city()
	_clear_world_children()
	left_city.emit(reason)


func _refresh_hud() -> void:
	if _header_label == null or _status_label == null:
		return
	var ident: Dictionary = _spawn_payload.get("identity", {}) as Dictionary
	var loc: Dictionary = _spawn_payload.get("location", {}) as Dictionary
	var st: Dictionary = _spawn_payload.get("character_state", {}) as Dictionary
	var cash_dollars := float(int(st.get("cash_cents", 0))) / 100.0
	var char_name := String(ident.get("name", "Citizen"))
	var city_name := String(loc.get("city_id", "oakland")).capitalize()
	var shard_id := String(loc.get("shard_id", ""))

	_header_label.text = "%s — %s (%s) | Entity #%d | Cash: $%.2f" % [
		char_name, city_name, shard_id, _local_entity_id, cash_dollars
	]

	var sim_cli := _coordinator.get_sim_client() if _coordinator != null else null
	var link_state := "DISCONNECTED"
	if _reconnecting_udp:
		link_state = "RECONNECTING UDP..."
	elif sim_cli != null and sim_cli.is_sim_authenticated():
		link_state = "PAUSED (GATEWAY SYNC)" if sim_cli.is_simulation_paused() else "ONLINE ENet 30Hz"
	var p_pos := _local_player.global_position if _local_player != null else Vector3.ZERO
	_status_label.text = "%s | Pos: (%.2f, %.2f, %.2f) | Nearby Players: %d | Esc: Cursor | Click: Look" % [
		link_state, p_pos.x, p_pos.y, p_pos.z, _remote_proxies.size()
	]


func leave_city_safely() -> Dictionary:
	if _coordinator == null:
		return {"ok": false, "code": "ERR_INVALID_STATE", "error": "Coordinator unavailable."}
	_leaving_in_progress = true
	var res := _coordinator.leave_active_city()
	_clear_world_children()
	left_city.emit("")
	return res


func _on_leave_pressed() -> void:
	leave_city_safely()


func _on_logout_pressed() -> void:
	if _coordinator == null:
		return
	_leaving_in_progress = true
	_coordinator.logout_account()
	_clear_world_children()
	logged_out.emit("Logged out.")


func _setup_m2_oakland_chunks(oak_world: Node3D) -> void:
	var net := OaklandRoadNetwork.load_default()
	if not net.is_loaded():
		return
	_road_network = net
	_road_visual_builder = OaklandRoadVisualBuilder.new(_road_network)
	_road_collision_builder = OaklandRoadCollisionBuilder.new(_road_network)
	_road_streamer = OaklandRoadStreamer.new(_road_network, 3, true)

	var grid_blocks := oak_world.get_node_or_null("CityGridBlocks") as Node3D
	if grid_blocks != null:
		# Open Block_0_0 street portals on client prediction shell to match M2 server world
		var b0_walls := grid_blocks.get_node_or_null("Block_0_0/SharedCollision/WorldBoundaryWalls")
		if b0_walls != null:
			b0_walls.get_parent().remove_child(b0_walls)
			b0_walls.free()
		_m2_chunks_root = Node3D.new()
		_m2_chunks_root.name = "M2StreamedBlocks"
		grid_blocks.add_child(_m2_chunks_root)


func _sync_m2_chunks(focus_pos: Vector3) -> void:
	if _road_streamer == null or _m2_chunks_root == null:
		return
	var diff := _road_streamer.update_active_positions([focus_pos])
	if not bool(diff.get("changed", false)):
		return
	for rm_bc: Vector2i in (diff["removed"] as Array):
		var rk := OaklandRoadNetwork.block_key(rm_bc)
		if _m2_chunk_nodes.has(rk):
			var node := _m2_chunk_nodes[rk] as Node3D
			_m2_chunk_nodes.erase(rk)
			if node != null and is_instance_valid(node):
				node.queue_free()
	for add_bc: Vector2i in (diff["added"] as Array):
		if add_bc == Vector2i.ZERO:
			continue
		var ak := OaklandRoadNetwork.block_key(add_bc)
		if not _m2_chunk_nodes.has(ak):
			var holder := Node3D.new()
			holder.name = "M2Block_%d_%d" % [add_bc.x, add_bc.y]
			holder.add_child(_road_visual_builder.build_block_visual_node(add_bc))
			holder.add_child(_road_collision_builder.build_block_collision_node(add_bc, true))
			_m2_chunks_root.add_child(holder)
			_m2_chunk_nodes[ak] = holder


func get_local_player() -> PlayerController:
	return _local_player


func get_remote_proxy_count() -> int:
	return _remote_proxies.size()


func get_remote_proxy(entity_id: int) -> RemotePlayerProxy:
	return _remote_proxies.get(entity_id, null) as RemotePlayerProxy
