class_name GatewayConfig
extends RefCounted
## Validated startup configuration for the centralized Auth & Persistence Gateway.

const DEFAULT_SECRET_ENV_VAR := "UNDERWORLD_GATEWAY_SECRET"

const DEFAULT_LISTEN_HOST := "127.0.0.1"
const DEFAULT_LISTEN_PORT := 7100
const DEFAULT_PBKDF2_ITERATIONS := GatewayAuthService.DEFAULT_PBKDF2_ITERATIONS
const DEFAULT_BUSY_TIMEOUT_MS := 5000
const DEFAULT_CITY_HEARTBEAT_TIMEOUT_SEC := 15
const DEFAULT_ACCOUNT_SESSION_TTL_SEC := 3600
const DEFAULT_JOIN_TICKET_TTL_SEC := GatewaySessionService.DEFAULT_TICKET_TTL_SECONDS
const DEFAULT_SESSION_LEASE_TTL_SEC := GatewaySessionService.DEFAULT_LEASE_TTL_SECONDS

var db_dir: String = ""
var listen_host: String = DEFAULT_LISTEN_HOST
var listen_port: int = DEFAULT_LISTEN_PORT
var synchronous_mode: String = SQLiteGatewayStore.SYNC_FULL
var auto_recover_corrupt: bool = false
var create_shutdown_backup: bool = true
var enable_network: bool = true
var busy_timeout_ms: int = DEFAULT_BUSY_TIMEOUT_MS
var pbkdf2_iterations: int = DEFAULT_PBKDF2_ITERATIONS
var internal_secret: String = ""
var city_heartbeat_timeout_sec: int = DEFAULT_CITY_HEARTBEAT_TIMEOUT_SEC
var account_session_ttl_sec: int = DEFAULT_ACCOUNT_SESSION_TTL_SEC
var join_ticket_ttl_sec: int = DEFAULT_JOIN_TICKET_TTL_SEC
var session_lease_ttl_sec: int = DEFAULT_SESSION_LEASE_TTL_SEC


func _init() -> void:
	db_dir = SQLiteGatewayStore.default_gateway_data_dir()


static func resolve_secret(explicit_secret: String, env_var_name: String = DEFAULT_SECRET_ENV_VAR, secret_file: String = "") -> String:
	## Resolves shared internal Gateway/City secret cleanly from explicit CLI flag, secret file, or environment variable.
	var direct := explicit_secret.strip_edges()
	if not direct.is_empty():
		return direct
	var fpath := secret_file.strip_edges()
	if not fpath.is_empty() and FileAccess.file_exists(fpath):
		var f := FileAccess.open(fpath, FileAccess.READ)
		if f != null:
			var from_file := f.get_as_text().strip_edges()
			f.close()
			if not from_file.is_empty():
				return from_file
	var env_key := env_var_name.strip_edges()
	if env_key.is_empty():
		env_key = DEFAULT_SECRET_ENV_VAR
	return OS.get_environment(env_key).strip_edges()


static func from_cmdline_args(args: PackedStringArray) -> GatewayConfig:
	var cfg := GatewayConfig.new()
	var explicit_secret := ""
	var secret_env := DEFAULT_SECRET_ENV_VAR
	var secret_file := ""
	for arg: String in args:
		if arg.begins_with("--gateway-db-dir="):
			cfg.db_dir = arg.substr("--gateway-db-dir=".length()).strip_edges()
		elif arg.begins_with("--gateway-host="):
			cfg.listen_host = arg.substr("--gateway-host=".length()).strip_edges()
		elif arg.begins_with("--gateway-port="):
			cfg.listen_port = int(arg.substr("--gateway-port=".length()))
		elif arg.begins_with("--gateway-sync="):
			cfg.synchronous_mode = arg.substr("--gateway-sync=".length()).strip_edges().to_upper()
		elif arg == "--gateway-recover":
			cfg.auto_recover_corrupt = true
		elif arg == "--gateway-no-shutdown-backup":
			cfg.create_shutdown_backup = false
		elif arg == "--gateway-no-network":
			cfg.enable_network = false
		elif arg.begins_with("--gateway-secret="):
			explicit_secret = arg.substr("--gateway-secret=".length()).strip_edges()
		elif arg.begins_with("--gateway-secret-env="):
			secret_env = arg.substr("--gateway-secret-env=".length()).strip_edges()
		elif arg.begins_with("--gateway-secret-file="):
			secret_file = arg.substr("--gateway-secret-file=".length()).strip_edges()
		elif arg.begins_with("--gateway-pbkdf2-iters="):
			cfg.pbkdf2_iterations = int(arg.substr("--gateway-pbkdf2-iters=".length()))
		elif arg.begins_with("--gateway-city-timeout="):
			cfg.city_heartbeat_timeout_sec = int(arg.substr("--gateway-city-timeout=".length()))
		elif arg.begins_with("--gateway-account-ttl="):
			cfg.account_session_ttl_sec = int(arg.substr("--gateway-account-ttl=".length()))
		elif arg.begins_with("--gateway-ticket-ttl="):
			cfg.join_ticket_ttl_sec = int(arg.substr("--gateway-ticket-ttl=".length()))
		elif arg.begins_with("--gateway-lease-ttl="):
			cfg.session_lease_ttl_sec = int(arg.substr("--gateway-lease-ttl=".length()))
	cfg.internal_secret = resolve_secret(explicit_secret, secret_env, secret_file)
	return cfg


func validate() -> Dictionary:
	var path_check := SQLiteGatewayStore.is_path_allowed_for_db(db_dir.path_join(GatewayPersistence.DB_FILENAME))
	if not path_check.get("ok", false):
		return {"ok": false, "code": "ERR_INVALID_CONFIG", "error": String(path_check.get("error", "Invalid db_dir."))}

	if synchronous_mode != SQLiteGatewayStore.SYNC_FULL and synchronous_mode != SQLiteGatewayStore.SYNC_NORMAL:
		return {"ok": false, "code": "ERR_INVALID_CONFIG", "error": "Invalid synchronous_mode: %s" % synchronous_mode}

	if enable_network:
		if listen_host.strip_edges().is_empty():
			return {"ok": false, "code": "ERR_INVALID_CONFIG", "error": "listen_host cannot be empty."}
		if listen_port < 1 or listen_port > 65535:
			return {"ok": false, "code": "ERR_INVALID_CONFIG", "error": "listen_port must be 1..65535 (got %d)." % listen_port}

	if pbkdf2_iterations < 1:
		return {"ok": false, "code": "ERR_INVALID_CONFIG", "error": "pbkdf2_iterations must be >= 1."}

	if busy_timeout_ms < 0:
		return {"ok": false, "code": "ERR_INVALID_CONFIG", "error": "busy_timeout_ms must be >= 0."}

	if city_heartbeat_timeout_sec < 1:
		return {"ok": false, "code": "ERR_INVALID_CONFIG", "error": "city_heartbeat_timeout_sec must be >= 1."}
	if account_session_ttl_sec < 60:
		return {"ok": false, "code": "ERR_INVALID_CONFIG", "error": "account_session_ttl_sec must be >= 60."}
	if join_ticket_ttl_sec < 5:
		return {"ok": false, "code": "ERR_INVALID_CONFIG", "error": "join_ticket_ttl_sec must be >= 5."}
	if session_lease_ttl_sec < 10:
		return {"ok": false, "code": "ERR_INVALID_CONFIG", "error": "session_lease_ttl_sec must be >= 10."}

	return {"ok": true, "resolved_db_dir": String(path_check["resolved_path"]).get_base_dir()}
