class_name CityConfig
extends RefCounted
## Validated startup configuration for standalone Oakland or Chicago city simulation processes.
## Holds zero database credentials and avoids hardcoded shared secrets.

const DEFAULT_SHARD_ID := "shard_01"
const DEFAULT_CITY_ID := ""
const DEFAULT_LISTEN_HOST := "127.0.0.1"
const DEFAULT_GATEWAY_HOST := GatewayConfig.DEFAULT_LISTEN_HOST
const DEFAULT_GATEWAY_PORT := GatewayConfig.DEFAULT_LISTEN_PORT
const DEFAULT_HEARTBEAT_INTERVAL_SEC := 5
const DEFAULT_RECONNECT_INTERVAL_MS := 250

const DEFAULT_CITY_PORTS := {
	"oakland": 7110,
	"chicago": 7120
}

var shard_id: String = DEFAULT_SHARD_ID
var city_id: String = DEFAULT_CITY_ID
var listen_host: String = DEFAULT_LISTEN_HOST
var listen_port: int = 0
var gateway_host: String = DEFAULT_GATEWAY_HOST
var gateway_port: int = DEFAULT_GATEWAY_PORT
var internal_secret: String = ""
var node_instance_id: String = ""
var heartbeat_interval_sec: int = DEFAULT_HEARTBEAT_INTERVAL_SEC
var reconnect_interval_ms: int = DEFAULT_RECONNECT_INTERVAL_MS


static func default_port_for_city(p_city_id: String) -> int:
	var clean := p_city_id.strip_edges()
	if DEFAULT_CITY_PORTS.has(clean):
		return int(DEFAULT_CITY_PORTS[clean])
	return 0


static func from_cmdline_args(args: PackedStringArray) -> CityConfig:
	var cfg := CityConfig.new()
	var explicit_secret := ""
	var secret_env := GatewayConfig.DEFAULT_SECRET_ENV_VAR
	var secret_file := ""

	for arg: String in args:
		if arg.begins_with("--shard-id="):
			cfg.shard_id = arg.substr("--shard-id=".length()).strip_edges()
		elif arg.begins_with("--city-id="):
			cfg.city_id = arg.substr("--city-id=".length()).strip_edges()
		elif arg.begins_with("--city-host="):
			cfg.listen_host = arg.substr("--city-host=".length()).strip_edges()
		elif arg.begins_with("--city-port="):
			cfg.listen_port = int(arg.substr("--city-port=".length()))
		elif arg.begins_with("--gateway-host="):
			cfg.gateway_host = arg.substr("--gateway-host=".length()).strip_edges()
		elif arg.begins_with("--gateway-port="):
			cfg.gateway_port = int(arg.substr("--gateway-port=".length()))
		elif arg.begins_with("--city-secret="):
			explicit_secret = arg.substr("--city-secret=".length()).strip_edges()
		elif arg.begins_with("--city-secret-env="):
			secret_env = arg.substr("--city-secret-env=".length()).strip_edges()
		elif arg.begins_with("--city-secret-file="):
			secret_file = arg.substr("--city-secret-file=".length()).strip_edges()
		elif arg.begins_with("--node-id="):
			cfg.node_instance_id = arg.substr("--node-id=".length()).strip_edges()
		elif arg.begins_with("--heartbeat-sec="):
			cfg.heartbeat_interval_sec = int(arg.substr("--heartbeat-sec=".length()))
		elif arg.begins_with("--reconnect-ms="):
			cfg.reconnect_interval_ms = int(arg.substr("--reconnect-ms=".length()))

	if cfg.listen_port <= 0 and not cfg.city_id.is_empty():
		cfg.listen_port = default_port_for_city(cfg.city_id)

	cfg.internal_secret = GatewayConfig.resolve_secret(explicit_secret, secret_env, secret_file)
	return cfg


func validate() -> Dictionary:
	var clean_shard := shard_id.strip_edges()
	var clean_city := city_id.strip_edges()
	if not WorldTopology.is_valid_shard_id(clean_shard):
		return {"ok": false, "code": "ERR_INVALID_SHARD", "error": "Invalid official shard_id '%s'." % shard_id}
	if not WorldTopology.is_valid_city_id(clean_city):
		return {"ok": false, "code": "ERR_INVALID_CITY", "error": "Invalid city_id '%s' (expected 'oakland' or 'chicago')." % city_id}
	if listen_host.strip_edges().is_empty():
		return {"ok": false, "code": "ERR_INVALID_CONFIG", "error": "listen_host cannot be empty."}
	if listen_port < 1 or listen_port > 65535:
		return {"ok": false, "code": "ERR_INVALID_PORT", "error": "city listen_port must be 1..65535 (got %d)." % listen_port}
	if gateway_host.strip_edges().is_empty():
		return {"ok": false, "code": "ERR_INVALID_CONFIG", "error": "gateway_host cannot be empty."}
	if gateway_port < 1 or gateway_port > 65535:
		return {"ok": false, "code": "ERR_INVALID_PORT", "error": "gateway_port must be 1..65535 (got %d)." % gateway_port}
	if heartbeat_interval_sec < 1:
		return {"ok": false, "code": "ERR_INVALID_CONFIG", "error": "heartbeat_interval_sec must be >= 1."}
	if reconnect_interval_ms < 50:
		return {"ok": false, "code": "ERR_INVALID_CONFIG", "error": "reconnect_interval_ms must be >= 50."}
	return {"ok": true}


func create_city_node() -> CitySimulationNode:
	var val := validate()
	if not val.get("ok", false):
		return null
	if city_id.strip_edges() == "oakland":
		return OaklandCityNode.new(
			shard_id, listen_host, listen_port, gateway_host, gateway_port,
			internal_secret, node_instance_id, heartbeat_interval_sec
		)
	return ChicagoCityNode.new(
		shard_id, listen_host, listen_port, gateway_host, gateway_port,
		internal_secret, node_instance_id, heartbeat_interval_sec
	)


func get_public_summary() -> Dictionary:
	## Safe log summary: intentionally omits internal_secret.
	return {
		"pid": OS.get_process_id(),
		"shard_id": shard_id,
		"city_id": city_id,
		"listen_host": listen_host,
		"listen_port": listen_port,
		"gateway_host": gateway_host,
		"gateway_port": gateway_port,
		"heartbeat_interval_sec": heartbeat_interval_sec
	}
