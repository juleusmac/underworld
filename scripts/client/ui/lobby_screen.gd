class_name LobbyScreen
extends Control
## Shard selection, Oakland/Chicago city selection, character creation, and city entry screen.

signal city_entered(spawn_payload: Dictionary)
signal logged_out()

var _coordinator: ClientSessionCoordinator = null
var _busy: bool = false
var _selected_shard_id: String = WorldTopology.LAUNCH_OFFICIAL_SHARDS[0]
var _selected_city_id: String = WorldTopology.DEFAULT_STARTING_CITY
var _shards_cache: Array = []
var _characters_cache: Array = []

@onready var _account_label: Label = %AccountLabel
@onready var _refresh_button: Button = %RefreshButton
@onready var _logout_button: Button = %LogoutButton
@onready var _shard_option: OptionButton = %ShardOption
@onready var _city_option: OptionButton = %CityOption
@onready var _shard_status_label: Label = %ShardStatusLabel
@onready var _character_list: ItemList = %CharacterList
@onready var _enter_city_button: Button = %EnterCityButton
@onready var _char_name_input: LineEdit = %CharNameInput
@onready var _new_shard_option: OptionButton = %NewShardOption
@onready var _new_city_option: OptionButton = %NewCityOption
@onready var _style_option: OptionButton = %StyleOption
@onready var _create_char_button: Button = %CreateCharButton
@onready var _feedback_label: Label = %LobbyFeedbackLabel


func _ready() -> void:
	theme = UnderworldTheme.build_theme()
	UnderworldTheme.style_primary_button(_enter_city_button)
	_refresh_button.pressed.connect(refresh_all)
	_logout_button.pressed.connect(_on_logout_pressed)
	_shard_option.item_selected.connect(_on_shard_selected)
	_city_option.item_selected.connect(_on_city_selected)
	_character_list.item_selected.connect(_on_character_selected)
	_enter_city_button.pressed.connect(_on_enter_city_pressed)
	_create_char_button.pressed.connect(_on_create_char_pressed)
	_char_name_input.text_submitted.connect(func(_t: String) -> void: _on_create_char_pressed())

	_populate_static_options()
	if _coordinator != null and _coordinator.is_authenticated():
		refresh_all()


func set_coordinator(coordinator: ClientSessionCoordinator) -> void:
	_coordinator = coordinator
	if is_node_ready() and _coordinator != null and _coordinator.is_authenticated():
		refresh_all()


func _populate_static_options() -> void:
	_shard_option.clear()
	_new_shard_option.clear()
	for s_id: String in WorldTopology.LAUNCH_OFFICIAL_SHARDS:
		_shard_option.add_item(s_id)
		_new_shard_option.add_item(s_id)

	_city_option.clear()
	_new_city_option.clear()
	for c_id: String in WorldTopology.CITIES_PER_SHARD:
		_city_option.add_item(c_id.capitalize())
		_new_city_option.add_item(c_id.capitalize())

	_style_option.clear()
	_style_option.add_item("Wool Coat & Fedora")
	_style_option.add_item("Dark Trench Coat")
	_style_option.add_item("Canvas Jacket & Cap")


func refresh_all() -> Dictionary:
	if _coordinator == null or not _coordinator.is_authenticated():
		return {"ok": false, "code": "ERR_NOT_AUTHENTICATED", "error": "Please sign in first."}

	_account_label.text = "Signed in: %s" % _coordinator.get_username()
	_set_busy(true)
	var shard_res := _coordinator.refresh_shards()
	var char_res := _coordinator.refresh_characters()
	_set_busy(false)

	if not shard_res.get("ok", false):
		_set_feedback(String(shard_res.get("error", "Failed loading shards.")), "error")
		return shard_res
	if not char_res.get("ok", false):
		_set_feedback(String(char_res.get("error", "Failed loading characters.")), "error")
		return char_res

	_shards_cache = _coordinator.get_cached_shards()
	_characters_cache = _coordinator.get_cached_characters()
	_render_shards()
	_render_characters()
	_set_feedback("Select an official shard, city, and character to enter.", "info")
	return {"ok": true}


func create_character_from_values(
	char_name: String,
	shard_id: String,
	city_id: String,
	appearance: Dictionary = {}
) -> Dictionary:
	if _coordinator == null:
		return {"ok": false, "code": "ERR_INVALID_STATE", "error": "Coordinator not set."}
	_char_name_input.text = char_name
	select_new_character_target(shard_id, city_id)
	return _execute_create_character(char_name, shard_id, city_id, appearance)


func select_shard_and_city(shard_id: String, city_id: String) -> void:
	for i: int in range(WorldTopology.LAUNCH_OFFICIAL_SHARDS.size()):
		if WorldTopology.LAUNCH_OFFICIAL_SHARDS[i] == shard_id:
			_shard_option.select(i)
			_selected_shard_id = shard_id
	for j: int in range(WorldTopology.CITIES_PER_SHARD.size()):
		if WorldTopology.CITIES_PER_SHARD[j] == city_id:
			_city_option.select(j)
			_selected_city_id = city_id
	_update_selected_shard_status()


func select_new_character_target(shard_id: String, city_id: String) -> void:
	for i: int in range(WorldTopology.LAUNCH_OFFICIAL_SHARDS.size()):
		if WorldTopology.LAUNCH_OFFICIAL_SHARDS[i] == shard_id:
			_new_shard_option.select(i)
	for j: int in range(WorldTopology.CITIES_PER_SHARD.size()):
		if WorldTopology.CITIES_PER_SHARD[j] == city_id:
			_new_city_option.select(j)


func enter_selected_character() -> Dictionary:
	if _coordinator == null:
		return {"ok": false, "code": "ERR_INVALID_STATE", "error": "Coordinator not set."}
	var sel := _character_list.get_selected_items()
	if sel.is_empty():
		var err := {"ok": false, "code": "ERR_NO_CHARACTER_SELECTED", "error": "Select or create a character first."}
		_set_feedback(err["error"], "error")
		return err
	var idx := sel[0]
	if idx < 0 or idx >= _characters_cache.size():
		return {"ok": false, "code": "ERR_INVALID_SELECTION", "error": "Invalid character selection."}
	var ch: Dictionary = _characters_cache[idx]
	var char_id := int(ch.get("id", 0))

	_set_busy(true)
	_set_feedback("Requesting Gateway join ticket for %s/%s..." % [_selected_shard_id, _selected_city_id], "accent")
	var res := _coordinator.request_and_enter_city(char_id, _selected_shard_id, _selected_city_id)
	_set_busy(false)

	if not res.get("ok", false):
		_set_feedback(String(res.get("error", "Failed entering city.")), "error")
		return res

	_set_feedback("Entered %s/%s cleanly." % [_selected_shard_id, _selected_city_id], "success")
	city_entered.emit(res["spawn"])
	return res


func _render_shards() -> void:
	_shard_option.clear()
	for s_var: Variant in _shards_cache:
		var s: Dictionary = s_var as Dictionary
		var s_id := String(s.get("shard_id", ""))
		var pop := int(s.get("active_players", 0))
		var cap := int(s.get("player_cap", WorldTopology.DEFAULT_SHARD_PLAYER_CAP))
		var cities: Dictionary = s.get("cities", {})
		var oak_st := "ONLINE" if bool(cities.get("oakland", {}).get("available", false)) else "OFFLINE"
		var chi_st := "ONLINE" if bool(cities.get("chicago", {}).get("available", false)) else "OFFLINE"
		_shard_option.add_item("%s (%d/%d • OAK:%s / CHI:%s)" % [s_id, pop, cap, oak_st, chi_st])

	var target_idx := 0
	for i: int in range(_shards_cache.size()):
		if String((_shards_cache[i] as Dictionary).get("shard_id", "")) == _selected_shard_id:
			target_idx = i
			break
	if not _shards_cache.is_empty():
		_shard_option.select(target_idx)
		_selected_shard_id = String((_shards_cache[target_idx] as Dictionary).get("shard_id", "shard_01"))
	_update_selected_shard_status()


func _update_selected_shard_status() -> void:
	for s_var: Variant in _shards_cache:
		var s: Dictionary = s_var as Dictionary
		if String(s.get("shard_id", "")) == _selected_shard_id:
			var c_info: Dictionary = s.get("cities", {}).get(_selected_city_id, {})
			var avail := bool(c_info.get("available", false))
			var state_txt := "ONLINE" if avail else String(c_info.get("state_name", "OFFLINE"))
			_shard_status_label.text = "%s / %s status: %s (Shard cap %d/%d)" % [
				_selected_shard_id,
				_selected_city_id.capitalize(),
				state_txt,
				int(s.get("active_players", 0)),
				int(s.get("player_cap", WorldTopology.DEFAULT_SHARD_PLAYER_CAP))
			]
			var color := UnderworldTheme.COLOR_SUCCESS if avail else UnderworldTheme.COLOR_MUTED
			_shard_status_label.add_theme_color_override("font_color", color)
			return
	_shard_status_label.text = "%s / %s status: UNKNOWN" % [_selected_shard_id, _selected_city_id.capitalize()]


func _render_characters() -> void:
	_character_list.clear()
	for ch_var: Variant in _characters_cache:
		var ch: Dictionary = ch_var as Dictionary
		var cash_dollars := float(int(ch.get("cash_cents", 0))) / 100.0
		var line := "%s  |  %s / %s  |  $%.2f" % [
			String(ch.get("name", "")),
			String(ch.get("shard_id", "")),
			String(ch.get("current_city_id", "")).capitalize(),
			cash_dollars
		]
		_character_list.add_item(line)
	if not _characters_cache.is_empty():
		_character_list.select(0)
		_sync_target_to_character(_characters_cache[0] as Dictionary)


func _sync_target_to_character(ch: Dictionary) -> void:
	var c_shard := String(ch.get("shard_id", ""))
	var c_city := String(ch.get("current_city_id", ""))
	if not c_shard.is_empty() and not c_city.is_empty():
		select_shard_and_city(c_shard, c_city)


func _appearance_from_style_index(idx: int) -> Dictionary:
	match idx:
		0:
			return {"coat": "wool", "hat": "fedora"}
		1:
			return {"coat": "trench", "hat": "none"}
		_:
			return {"coat": "canvas", "hat": "cap"}


func _execute_create_character(
	char_name: String,
	shard_id: String,
	city_id: String,
	appearance: Dictionary
) -> Dictionary:
	if _busy:
		return {"ok": false, "code": "ERR_BUSY", "error": "Operation already in progress."}
	var clean_name := char_name.strip_edges()
	if clean_name.is_empty():
		var err := {"ok": false, "code": "ERR_MISSING_NAME", "error": "Enter a character name (3-24 characters)."}
		_set_feedback(err["error"], "error")
		return err

	_set_busy(true)
	_set_feedback("Creating character '%s' on %s (%s)..." % [clean_name, shard_id, city_id.capitalize()], "accent")
	var res := _coordinator.create_character(clean_name, shard_id, city_id, appearance)
	_set_busy(false)

	if not res.get("ok", false):
		_set_feedback(String(res.get("error", "Character creation failed.")), "error")
		return res

	_char_name_input.text = ""
	_characters_cache = _coordinator.get_cached_characters()
	_render_characters()
	var created_id := int(res.get("data", {}).get("character", {}).get("id", 0))
	for i: int in range(_characters_cache.size()):
		if int((_characters_cache[i] as Dictionary).get("id", 0)) == created_id:
			_character_list.select(i)
			_sync_target_to_character(_characters_cache[i] as Dictionary)
			break
	_set_feedback("Character '%s' created cleanly." % clean_name, "success")
	return res


func _set_busy(busy: bool) -> void:
	_busy = busy
	_refresh_button.disabled = busy
	_logout_button.disabled = busy
	_enter_city_button.disabled = busy
	_create_char_button.disabled = busy


func _set_feedback(msg: String, kind: String = "info") -> void:
	_feedback_label.text = msg
	match kind:
		"error":
			_feedback_label.add_theme_color_override("font_color", UnderworldTheme.COLOR_ERROR)
		"success":
			_feedback_label.add_theme_color_override("font_color", UnderworldTheme.COLOR_SUCCESS)
		"accent":
			_feedback_label.add_theme_color_override("font_color", UnderworldTheme.COLOR_GOLD)
		_:
			_feedback_label.add_theme_color_override("font_color", UnderworldTheme.COLOR_MUTED)


func _on_shard_selected(idx: int) -> void:
	if idx >= 0 and idx < _shards_cache.size():
		_selected_shard_id = String((_shards_cache[idx] as Dictionary).get("shard_id", "shard_01"))
	elif idx >= 0 and idx < WorldTopology.LAUNCH_OFFICIAL_SHARDS.size():
		_selected_shard_id = WorldTopology.LAUNCH_OFFICIAL_SHARDS[idx]
	_update_selected_shard_status()


func _on_city_selected(idx: int) -> void:
	if idx >= 0 and idx < WorldTopology.CITIES_PER_SHARD.size():
		_selected_city_id = WorldTopology.CITIES_PER_SHARD[idx]
	_update_selected_shard_status()


func _on_character_selected(idx: int) -> void:
	if idx >= 0 and idx < _characters_cache.size():
		_sync_target_to_character(_characters_cache[idx] as Dictionary)


func _on_enter_city_pressed() -> void:
	enter_selected_character()


func _on_create_char_pressed() -> void:
	var s_idx := _new_shard_option.selected
	var c_idx := _new_city_option.selected
	var target_shard := WorldTopology.LAUNCH_OFFICIAL_SHARDS[maxi(0, s_idx)]
	var target_city := WorldTopology.CITIES_PER_SHARD[maxi(0, c_idx)]
	var app := _appearance_from_style_index(_style_option.selected)
	_execute_create_character(_char_name_input.text, target_shard, target_city, app)


func _on_logout_pressed() -> void:
	if _coordinator != null:
		_coordinator.logout_account()
	logged_out.emit()
