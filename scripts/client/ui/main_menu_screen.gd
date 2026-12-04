class_name MainMenuScreen
extends Control
## Official 1929 GAME ST. — THE UNDERWORLD entry menu with Gateway endpoint check.

signal enter_auth_requested()
signal quit_requested()

var _coordinator: ClientSessionCoordinator = null

@onready var _host_input: LineEdit = %GatewayHostInput
@onready var _port_input: LineEdit = %GatewayPortInput
@onready var _status_label: Label = %StatusLabel
@onready var _enter_button: Button = %EnterButton
@onready var _ping_button: Button = %PingButton
@onready var _quit_button: Button = %QuitButton


func _ready() -> void:
	theme = UnderworldTheme.build_theme()
	UnderworldTheme.style_primary_button(_enter_button)
	_enter_button.pressed.connect(_on_enter_pressed)
	_ping_button.pressed.connect(_on_ping_pressed)
	_quit_button.pressed.connect(_on_quit_pressed)
	_sync_endpoint_fields()


func set_coordinator(coordinator: ClientSessionCoordinator) -> void:
	_coordinator = coordinator
	if is_node_ready():
		_sync_endpoint_fields()


func _sync_endpoint_fields() -> void:
	if _coordinator != null:
		_host_input.text = _coordinator.gateway_host
		_port_input.text = str(_coordinator.gateway_port)


func _apply_endpoint() -> bool:
	if _coordinator == null:
		_set_status("Client session coordinator is unavailable.", true)
		return false
	var host_txt := _host_input.text.strip_edges()
	var port_val := int(_port_input.text.strip_edges())
	var res := _coordinator.set_gateway_endpoint(host_txt, port_val)
	if not res.get("ok", false):
		_set_status(String(res.get("error", "Invalid Gateway endpoint.")), true)
		return false
	return true


func _set_status(msg: String, is_error: bool = false, is_success: bool = false) -> void:
	_status_label.text = msg
	if is_error:
		_status_label.add_theme_color_override("font_color", UnderworldTheme.COLOR_ERROR)
	elif is_success:
		_status_label.add_theme_color_override("font_color", UnderworldTheme.COLOR_SUCCESS)
	else:
		_status_label.add_theme_color_override("font_color", UnderworldTheme.COLOR_MUTED)


func _on_ping_pressed() -> void:
	if not _apply_endpoint():
		return
	_set_status("Checking Gateway health at %s:%d..." % [_coordinator.gateway_host, _coordinator.gateway_port])
	var res := _coordinator.check_gateway_health()
	if not res.get("ok", false):
		_set_status(String(res.get("error", "Gateway unreachable.")), true)
		return
	var data: Dictionary = res.get("data", {})
	var ready_flag := bool(data.get("ready", false))
	var online_cities := int(data.get("online_cities", 0))
	if ready_flag:
		_set_status("Gateway ONLINE (online cities: %d)." % online_cities, false, true)
	else:
		_set_status("Gateway responded but is not ready yet.", true)


func _on_enter_pressed() -> void:
	if not _apply_endpoint():
		return
	enter_auth_requested.emit()


func _on_quit_pressed() -> void:
	quit_requested.emit()
