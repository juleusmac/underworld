extends SceneTree
## Headless CLI entrypoint for the centralized Authentication & Persistence Gateway process.

var _gateway: GatewayServer = GatewayServer.new()
var _quit_after_ready: bool = false
var _started_cleanly: bool = false


func _init() -> void:
	call_deferred("_boot")


func _boot() -> void:
	var user_args := OS.get_cmdline_user_args()
	for arg: String in user_args:
		if arg == "--quit-after-ready":
			_quit_after_ready = true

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
		var shut := _gateway.shutdown()
		if not shut.get("ok", false):
			printerr("GATEWAY_SHUTDOWN_FAILED error=%s" % String(shut.get("error", "")))
			quit(1)
			return
		print("GATEWAY_STOPPED clean=true")
		quit(0)


func _process(_delta: float) -> bool:
	if _started_cleanly and _gateway.is_ready():
		_gateway.poll_network()
	return false


func _finalize() -> void:
	if _gateway != null and _gateway.get_state() != GatewayServer.State.STOPPED:
		_gateway.shutdown()
