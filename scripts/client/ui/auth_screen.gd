class_name AuthScreen
extends Control
## Gateway account authentication & registration screen (TCP-backed, zero local auth fallback).

signal authenticated()
signal back_requested()

var _coordinator: ClientSessionCoordinator = null
var _busy: bool = false

@onready var _endpoint_label: Label = %EndpointLabel
@onready var _username_input: LineEdit = %UsernameInput
@onready var _password_input: LineEdit = %PasswordInput
@onready var _feedback_label: Label = %FeedbackLabel
@onready var _login_button: Button = %LoginButton
@onready var _register_button: Button = %RegisterButton
@onready var _back_button: Button = %BackButton


func _ready() -> void:
	theme = UnderworldTheme.build_theme()
	UnderworldTheme.style_primary_button(_login_button)
	_login_button.pressed.connect(_on_login_pressed)
	_register_button.pressed.connect(_on_register_pressed)
	_back_button.pressed.connect(_on_back_pressed)
	_username_input.text_submitted.connect(func(_t: String) -> void: _password_input.grab_focus())
	_password_input.text_submitted.connect(func(_t: String) -> void: _on_login_pressed())
	_refresh_header()


func set_coordinator(coordinator: ClientSessionCoordinator) -> void:
	_coordinator = coordinator
	if is_node_ready():
		_refresh_header()


func _refresh_header() -> void:
	if _coordinator != null:
		_endpoint_label.text = "Gateway Server: %s:%d" % [_coordinator.gateway_host, _coordinator.gateway_port]


func _set_busy(busy: bool) -> void:
	_busy = busy
	_login_button.disabled = busy
	_register_button.disabled = busy
	_back_button.disabled = busy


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


func submit_login(username: String, password: String) -> Dictionary:
	if _coordinator == null:
		return {"ok": false, "code": "ERR_INVALID_STATE", "error": "Coordinator not set."}
	_username_input.text = username
	_password_input.text = password
	return _execute_login(username, password)


func submit_registration(username: String, password: String) -> Dictionary:
	if _coordinator == null:
		return {"ok": false, "code": "ERR_INVALID_STATE", "error": "Coordinator not set."}
	_username_input.text = username
	_password_input.text = password
	return _execute_register(username, password)


func _execute_login(username: String, password: String) -> Dictionary:
	if _busy:
		return {"ok": false, "code": "ERR_BUSY", "error": "Authentication already in progress."}
	if username.strip_edges().is_empty() or password.is_empty():
		var empty_err := {"ok": false, "code": "ERR_MISSING_FIELDS", "error": "Username and password are required."}
		_set_feedback(empty_err["error"], "error")
		return empty_err

	_set_busy(true)
	_set_feedback("Signing into Gateway...", "accent")
	var res := _coordinator.login_account(username.strip_edges(), password)
	_set_busy(false)

	if not res.get("ok", false):
		_set_feedback(String(res.get("error", "Login failed.")), "error")
		return res

	_password_input.text = ""
	_set_feedback("Authenticated cleanly. Loading lobby...", "success")
	authenticated.emit()
	return res


func _execute_register(username: String, password: String) -> Dictionary:
	if _busy:
		return {"ok": false, "code": "ERR_BUSY", "error": "Registration already in progress."}
	if username.strip_edges().is_empty() or password.is_empty():
		var empty_err := {"ok": false, "code": "ERR_MISSING_FIELDS", "error": "Enter desired username and password (8+ characters recommended)."}
		_set_feedback(empty_err["error"], "error")
		return empty_err

	_set_busy(true)
	_set_feedback("Registering account with Gateway...", "accent")
	var reg_res := _coordinator.register_account(username.strip_edges(), password)
	if not reg_res.get("ok", false):
		_set_busy(false)
		_set_feedback(String(reg_res.get("error", "Account registration failed.")), "error")
		return reg_res

	_set_feedback("Account created. Signing in...", "accent")
	var login_res := _coordinator.login_account(username.strip_edges(), password)
	_set_busy(false)
	if not login_res.get("ok", false):
		_set_feedback("Account created! Please sign in: %s" % String(login_res.get("error", "")), "error")
		return login_res

	_password_input.text = ""
	_set_feedback("Account registered and signed in.", "success")
	authenticated.emit()
	return login_res


func _on_login_pressed() -> void:
	_execute_login(_username_input.text, _password_input.text)


func _on_register_pressed() -> void:
	_execute_register(_username_input.text, _password_input.text)


func _on_back_pressed() -> void:
	_password_input.text = ""
	back_requested.emit()
