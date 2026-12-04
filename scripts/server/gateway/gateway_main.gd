extends SceneTree
## Headless CLI entrypoint for the centralized Authentication & Persistence Gateway process.

var _gateway: GatewayServer = GatewayServer.new()
var _quit_after_ready: bool = false
var _shutdown_file: String = ""
var _started_cleanly: bool = false
var _shutting_down: bool = false


func _init() -> void:
	call_deferred("_boot")


func _boot() -> void:
	var user_args := OS.get_cmdline_user_args()
	for arg: String in user_args:
		if arg == "--quit-after-ready":
			_quit_after_ready = true
		elif arg.begins_with("--shutdown-file="):
			_shutdown_file = arg.substr("--shutdown-file=".length()).strip_edges()

	var config := GatewayConfig.from_cmdline_args(user_args)
	var start_res := _gateway.startup(config)
	if not start_res.get("ok", false):
		printerr("GATEWAY_STARTUP_FAILED code=%s error=%s" % [
			String(start_res.get("code", "ERR_UNKNOWN")),
			String(start_res.get("error", "Unknown error"))
		])
		quit(1)
		return

	_started_cleanly = true
	print("GATEWAY_READY %s" % JSON.stringify(_gateway.get_health_report()))

	if _quit_after_ready:
		_stop_and_quit()


func _stop_and_quit() -> void:
	if _shutting_down:
		return
	_shutting_down = true
	var shut := _gateway.shutdown()
	if not shut.get("ok", false):
		printerr("GATEWAY_SHUTDOWN_FAILED error=%s" % String(shut.get("error", "")))
		quit(1)
		return
	print("GATEWAY_STOPPED clean=true")
	quit(0)


func _notification(what: int) -> void:
	if what == Node.NOTIFICATION_WM_CLOSE_REQUEST:
		_stop_and_quit()


func _process(_delta: float) -> bool:
	if _shutting_down:
		return true
	if not _shutdown_file.is_empty() and FileAccess.file_exists(_shutdown_file):
		_stop_and_quit()
		return true
	if _started_cleanly and _gateway.is_ready():
		var handled := _gateway.poll_network()
		if handled == 0:
			OS.delay_msec(2)
	return false


func _finalize() -> void:
	if _gateway != null and _gateway.get_state() != GatewayServer.State.STOPPED:
		_gateway.shutdown()
