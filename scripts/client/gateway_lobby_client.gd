class_name GatewayLobbyClient
extends RefCounted
## Client-side Gateway connector for account registration, login, shard/character selection, and join tickets.
## Holds zero SQLite dependencies and zero internal city secrets.

var _tcp: GatewayTcpClient = GatewayTcpClient.new()
var _session_token: String = ""
var _account_id: int = 0
var _username: String = ""


func set_pump_callback(pump: Callable) -> void:
	_tcp.set_pump_callback(pump)


func connect_to_gateway(host: String, port: int, timeout_ms: int = 2000) -> Dictionary:
	return _tcp.connect_to_gateway(host, port, timeout_ms)


func disconnect_from_gateway() -> void:
	_session_token = ""
	_account_id = 0
	_username = ""
	_tcp.disconnect_from_gateway()


func is_connected_to_gateway() -> bool:
	return _tcp.is_gateway_connected()


func is_authenticated() -> bool:
	return not _session_token.is_empty() and _account_id > 0


func get_session_token() -> String:
	return _session_token


func get_account_id() -> int:
	return _account_id


func get_username() -> String:
	return _username


func register(username: String, password: String, request_id: String = "") -> Dictionary:
	return _tcp.auth_register(username, password, request_id)


func login(username: String, password: String) -> Dictionary:
	var resp := _tcp.auth_login(username, password)
	if resp.get("ok", false):
		var data: Dictionary = resp["data"]
		_session_token = String(data.get("session_token", ""))
		_account_id = int(data.get("account_id", 0))
		_username = String(data.get("username", ""))
	return resp


func logout() -> Dictionary:
	if _session_token.is_empty():
		return {"ok": true, "already_logged_out": true}
	var token := _session_token
	_session_token = ""
	_account_id = 0
	_username = ""
	return _tcp.auth_logout(token)


func list_shards() -> Dictionary:
	if not is_authenticated():
		return GatewayProtocol.make_error_response("", GatewayProtocol.MSG_LIST_SHARDS, "ERR_NOT_AUTHENTICATED", "Login required before selecting a shard.")
	return _tcp.list_shards(_session_token)


func list_characters() -> Dictionary:
	if not is_authenticated():
		return GatewayProtocol.make_error_response("", GatewayProtocol.MSG_LIST_CHARACTERS, "ERR_NOT_AUTHENTICATED", "Login required before listing characters.")
	return _tcp.list_characters(_session_token)


func create_character(
	char_name: String,
	shard_id: String,
	starting_city_id: String = WorldTopology.DEFAULT_STARTING_CITY,
	appearance: Dictionary = {},
	request_id: String = ""
) -> Dictionary:
	if not is_authenticated():
		return GatewayProtocol.make_error_response("", GatewayProtocol.MSG_CREATE_CHARACTER, "ERR_NOT_AUTHENTICATED", "Login required before creating a character.")
	return _tcp.create_character(_session_token, char_name, shard_id, starting_city_id, appearance, request_id)


func request_join_ticket(character_id: int, shard_id: String, city_id: String) -> Dictionary:
	if not is_authenticated():
		return GatewayProtocol.make_error_response("", GatewayProtocol.MSG_REQUEST_JOIN_TICKET, "ERR_NOT_AUTHENTICATED", "Login required before requesting a join ticket.")
	return _tcp.request_join_ticket(_session_token, character_id, shard_id, city_id)


func recover_transfer(character_id: int) -> Dictionary:
	if not is_authenticated():
		return GatewayProtocol.make_error_response("", GatewayProtocol.MSG_RECOVER_TRANSFER, "ERR_NOT_AUTHENTICATED", "Login required before recovering a transfer session.")
	return _tcp.recover_transfer(_session_token, character_id)


func get_transport() -> GatewayTcpClient:
	return _tcp
