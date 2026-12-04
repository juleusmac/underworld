class_name ClientApp
extends Node
## Client application shell managing screen transitions for 1929 GAME ST. — THE UNDERWORLD.
## Strictly presentation + online coordination: holds zero SQLite dependencies or server secrets.

enum Screen {
	MAIN_MENU,
	AUTH,
	LOBBY,
	SESSION_STAGING,
	CITY_WORLD
}

const SCENE_MAIN_MENU := preload("res://scenes/ui/main_menu_screen.tscn")
const SCENE_AUTH := preload("res://scenes/ui/auth_screen.tscn")
const SCENE_LOBBY := preload("res://scenes/ui/lobby_screen.tscn")
const SCENE_SESSION_STAGING := preload("res://scenes/ui/session_staging_screen.tscn")
const SCENE_ONLINE_CITY_WORLD := preload("res://scenes/world/online_city_world.tscn")

var _coordinator: ClientSessionCoordinator = null
var _screen_host: Control = null
var _current_screen: Screen = Screen.MAIN_MENU
var _active_view: Node = null


func _ready() -> void:
	_coordinator = get_node_or_null("SessionCoordinator") as ClientSessionCoordinator
	if _coordinator == null:
		_coordinator = ClientSessionCoordinator.new()
		_coordinator.name = "SessionCoordinator"
		add_child(_coordinator)

	_screen_host = get_node_or_null("UILayer/ScreenHost") as Control
	if _screen_host == null:
		var ui_layer := CanvasLayer.new()
		ui_layer.name = "UILayer"
		add_child(ui_layer)
		_screen_host = Control.new()
		_screen_host.name = "ScreenHost"
		_screen_host.set_anchors_preset(Control.PRESET_FULL_RECT)
		ui_layer.add_child(_screen_host)

	_apply_cmdline_endpoint_overrides()
	navigate_to(Screen.MAIN_MENU)


func _apply_cmdline_endpoint_overrides() -> void:
	var host := _coordinator.gateway_host
	var port := _coordinator.gateway_port
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--gateway-host="):
			host = arg.substr("--gateway-host=".length()).strip_edges()
		elif arg.begins_with("--gateway-port="):
			port = int(arg.substr("--gateway-port=".length()))
	_coordinator.set_gateway_endpoint(host, port)


func _notification(what: int) -> void:
	if what == Node.NOTIFICATION_WM_CLOSE_REQUEST:
		if _coordinator != null:
			_coordinator.shutdown_connections()


func _exit_tree() -> void:
	if _coordinator != null:
		_coordinator.shutdown_connections()


func get_coordinator() -> ClientSessionCoordinator:
	return _coordinator


func get_current_screen() -> Screen:
	return _current_screen


func get_current_screen_name() -> String:
	match _current_screen:
		Screen.MAIN_MENU:
			return "MAIN_MENU"
		Screen.AUTH:
			return "AUTH"
		Screen.LOBBY:
			return "LOBBY"
		Screen.SESSION_STAGING:
			return "SESSION_STAGING"
		Screen.CITY_WORLD:
			return "CITY_WORLD"
		_:
			return "UNKNOWN"


func get_active_view() -> Node:
	return _active_view


func navigate_to(screen: Screen, context: Dictionary = {}) -> void:
	if _active_view != null:
		_active_view.queue_free()
		_active_view = null

	_current_screen = screen
	match screen:
		Screen.MAIN_MENU:
			var menu := SCENE_MAIN_MENU.instantiate() as MainMenuScreen
			menu.set_coordinator(_coordinator)
			menu.enter_auth_requested.connect(func() -> void: navigate_to(Screen.AUTH))
			menu.quit_requested.connect(_on_quit_requested)
			_mount_view(menu)
		Screen.AUTH:
			var auth := SCENE_AUTH.instantiate() as AuthScreen
			auth.set_coordinator(_coordinator)
			auth.authenticated.connect(func() -> void: navigate_to(Screen.LOBBY))
			auth.back_requested.connect(func() -> void: navigate_to(Screen.MAIN_MENU))
			_mount_view(auth)
		Screen.LOBBY:
			var lobby := SCENE_LOBBY.instantiate() as LobbyScreen
			lobby.set_coordinator(_coordinator)
			lobby.city_entered.connect(func(spawn_payload: Dictionary) -> void:
				var cid := String(spawn_payload.get("location", {}).get("city_id", ""))
				if cid == "oakland":
					navigate_to(Screen.CITY_WORLD, {"spawn": spawn_payload})
				else:
					navigate_to(Screen.SESSION_STAGING, {"spawn": spawn_payload})
			)
			lobby.logged_out.connect(func() -> void: navigate_to(Screen.AUTH))
			_mount_view(lobby)
		Screen.SESSION_STAGING:
			var staging := SCENE_SESSION_STAGING.instantiate() as SessionStagingScreen
			staging.set_coordinator(_coordinator)
			staging.left_city.connect(func() -> void: navigate_to(Screen.LOBBY))
			_mount_view(staging)
			staging.display_spawn(context.get("spawn", {}) as Dictionary)
		Screen.CITY_WORLD:
			var city_world := SCENE_ONLINE_CITY_WORLD.instantiate() as OnlineCityWorld
			city_world.set_coordinator(_coordinator)
			city_world.left_city.connect(func(msg: String) -> void:
				navigate_to(Screen.LOBBY)
				if not msg.is_empty() and _active_view is LobbyScreen:
					var lb := _active_view as LobbyScreen
					if lb._feedback_label != null:
						lb._feedback_label.text = msg
			)
			city_world.logged_out.connect(func(_msg: String) -> void: navigate_to(Screen.AUTH))
			_mount_view(city_world)
			city_world.enter_online_world(context.get("spawn", {}) as Dictionary)


func _mount_view(view: Control) -> void:
	_screen_host.add_child(view)
	_active_view = view


func _on_quit_requested() -> void:
	if _coordinator != null:
		_coordinator.shutdown_connections()
	get_tree().quit(0)
