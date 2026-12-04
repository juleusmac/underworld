class_name GatewayCharacterService
extends RefCounted
## Centralized character creation, dual-city state persistence, and checkpoint ledger commits.

const MAX_CHARACTERS_PER_ACCOUNT := 4
const MIN_NAME_LEN := 3
const MAX_NAME_LEN := 24

var _persistence: GatewayPersistence = null
var _name_regex: RegEx = RegEx.new()


func _init(persistence: GatewayPersistence) -> void:
	_persistence = persistence
	_name_regex.compile("^[A-Za-z0-9_ -]+$")


func validate_character_name(raw_name: String) -> Dictionary:
	var clean := raw_name.strip_edges()
	if clean.length() < MIN_NAME_LEN or clean.length() > MAX_NAME_LEN:
		return {"ok": false, "error": "Character name must be %d-%d characters." % [MIN_NAME_LEN, MAX_NAME_LEN]}
	if _name_regex.search(clean) == null:
		return {"ok": false, "error": "Character name contains invalid characters."}
	return {"ok": true, "name": clean, "name_norm": clean.to_lower()}


static func get_character_snapshot_in_tx(store: SQLiteGatewayStore, character_id: int) -> Dictionary:
	var char_rows := store.query_rows(
		"""SELECT id, account_id, name, shard_id, current_city_id, cash_cents, bank_cents,
		career_id, career_rank_key, influence_state_json, appearance_json, created_at, updated_at
		FROM characters WHERE id = ?;""",
		[character_id]
	)
	if not store.get_last_error().is_empty():
		return {"ok": false, "error": store.get_last_error()}
	if char_rows.is_empty():
		return {"ok": false, "code": "ERR_CHARACTER_NOT_FOUND", "error": "Character not found."}

	var city_rows := store.query_rows(
		"""SELECT city_id, heat_level, reputation_score, pos_x, pos_y, pos_z, city_data_json, updated_at
		FROM character_city_states WHERE character_id = ? ORDER BY city_id ASC;""",
		[character_id]
	)
	if not store.get_last_error().is_empty():
		return {"ok": false, "error": store.get_last_error()}

	var city_states := {}
	for row_var: Variant in city_rows:
		var row: Dictionary = row_var as Dictionary
		city_states[String(row["city_id"])] = row

	var snapshot: Dictionary = (char_rows[0] as Dictionary).duplicate(true)
	snapshot["city_states"] = city_states
	return {"ok": true, "character": snapshot}


static func apply_checkpoint_in_tx(
	store: SQLiteGatewayStore,
	character_id: int,
	shard_id: String,
	city_id: String,
	patch: Dictionary,
	ts: int,
	ledger_request_id: String = ""
) -> Dictionary:
	if not WorldTopology.is_valid_city_id(city_id):
		return {"ok": false, "error": "Invalid city_id: %s" % city_id}

	var char_rows := store.query_rows(
		"SELECT cash_cents, bank_cents, shard_id FROM characters WHERE id = ?;",
		[character_id]
	)
	if not store.get_last_error().is_empty():
		return {"ok": false, "error": store.get_last_error()}
	if char_rows.is_empty():
		return {"ok": false, "code": "ERR_CHARACTER_NOT_FOUND", "error": "Character not found."}

	var char_row: Dictionary = char_rows[0]
	var cur_cash := int(char_row["cash_cents"])
	var cur_bank := int(char_row["bank_cents"])
	var delta_cash := int(patch.get("delta_cash_cents", 0))
	var delta_bank := int(patch.get("delta_bank_cents", 0))

	if cur_cash + delta_cash < 0:
		return {"ok": false, "code": "ERR_INSUFFICIENT_CASH", "error": "Cash balance cannot become negative."}
	if cur_bank + delta_bank < 0:
		return {"ok": false, "code": "ERR_INSUFFICIENT_BANK", "error": "Bank balance cannot become negative."}

	if delta_cash != 0 or delta_bank != 0:
		var reason := String(patch.get("ledger_reason", "checkpoint_adjustment")).strip_edges()
		if reason.is_empty():
			reason = "checkpoint_adjustment"
		var ledger_req := ledger_request_id if not ledger_request_id.is_empty() else "ledger_%d_%d_%s" % [
			character_id, ts, Crypto.new().generate_random_bytes(8).hex_encode()
		]
		if not store.execute(
			"UPDATE characters SET cash_cents = ?, bank_cents = ?, updated_at = ? WHERE id = ?;",
			[cur_cash + delta_cash, cur_bank + delta_bank, ts, character_id]
		):
			return {"ok": false, "error": store.get_last_error()}

		if not store.execute(
			"""INSERT INTO economy_ledger
			(character_id, shard_id, city_id, delta_cash_cents, delta_bank_cents, reason, request_id, created_at)
			VALUES (?, ?, ?, ?, ?, ?, ?, ?);""",
			[character_id, shard_id, city_id, delta_cash, delta_bank, reason, ledger_req, ts]
		):
			return {"ok": false, "error": store.get_last_error()}

	var state_rows := store.query_rows(
		"SELECT heat_level, reputation_score, pos_x, pos_y, pos_z, city_data_json FROM character_city_states WHERE character_id = ? AND city_id = ?;",
		[character_id, city_id]
	)
	if not store.get_last_error().is_empty():
		return {"ok": false, "error": store.get_last_error()}
	if state_rows.is_empty():
		return {"ok": false, "error": "Missing city state for character=%d city=%s." % [character_id, city_id]}

	var st: Dictionary = state_rows[0]
	var heat := maxi(0, int(patch.get("heat_level", st["heat_level"])))
	var rep := int(patch.get("reputation_score", st["reputation_score"]))
	var px := float(patch.get("pos_x", st["pos_x"]))
	var py := float(patch.get("pos_y", st["pos_y"]))
	var pz := float(patch.get("pos_z", st["pos_z"]))
	var city_json := String(st["city_data_json"])
	if patch.has("city_data"):
		var cd_var: Variant = patch["city_data"]
		if typeof(cd_var) == TYPE_DICTIONARY:
			city_json = JSON.stringify(cd_var)
		elif typeof(cd_var) == TYPE_STRING:
			var parsed_cd: Variant = JSON.parse_string(String(cd_var))
			if typeof(parsed_cd) != TYPE_DICTIONARY:
				return {"ok": false, "code": "ERR_INVALID_PATCH", "error": "city_data string must parse to a JSON object."}
			city_json = String(cd_var)
		else:
			return {"ok": false, "code": "ERR_INVALID_PATCH", "error": "city_data must be a Dictionary or JSON object String."}

	if not store.execute(
		"""UPDATE character_city_states
		SET heat_level = ?, reputation_score = ?, pos_x = ?, pos_y = ?, pos_z = ?, city_data_json = ?, updated_at = ?
		WHERE character_id = ? AND city_id = ?;""",
		[heat, rep, px, py, pz, city_json, ts, character_id, city_id]
	):
		return {"ok": false, "error": store.get_last_error()}

	return get_character_snapshot_in_tx(store, character_id)


func create_character(
	account_id: int,
	char_name: String,
	shard_id: String,
	starting_city_id: String = WorldTopology.DEFAULT_STARTING_CITY,
	appearance: Dictionary = {},
	now_ts: int = -1,
	request_id: String = ""
) -> Dictionary:
	if _persistence == null or not _persistence.is_ready():
		return {"ok": false, "error": "Gateway persistence is not ready."}

	var clean_shard := shard_id.strip_edges()
	var clean_city := starting_city_id.strip_edges()
	if not WorldTopology.is_valid_shard_id(clean_shard):
		return {"ok": false, "code": "ERR_INVALID_SHARD", "error": "Invalid official shard_id: %s" % shard_id}
	if not WorldTopology.is_valid_city_id(clean_city):
		return {"ok": false, "code": "ERR_INVALID_CITY", "error": "Invalid city_id: %s" % starting_city_id}

	var name_check := validate_character_name(char_name)
	if not name_check.get("ok", false):
		return name_check

	var clean_name := String(name_check["name"])
	var norm_name := String(name_check["name_norm"])
	var appearance_json := JSON.stringify(appearance)
	var ts := now_ts if now_ts >= 0 else int(Time.get_unix_time_from_system())

	return _persistence.execute_write("create_character", func(store: SQLiteGatewayStore) -> Dictionary:
		var acct_rows := store.query_rows("SELECT id, status FROM accounts WHERE id = ?;", [account_id])
		if acct_rows.is_empty():
			return {"ok": false, "code": "ERR_ACCOUNT_NOT_FOUND", "error": "Account not found."}
		if String(acct_rows[0]["status"]) != "active":
			return {"ok": false, "code": "ERR_ACCOUNT_DISABLED", "error": "Account is not active."}

		var count_rows := store.query_rows("SELECT COUNT(*) AS cnt FROM characters WHERE account_id = ?;", [account_id])
		if not count_rows.is_empty() and int(count_rows[0]["cnt"]) >= MAX_CHARACTERS_PER_ACCOUNT:
			return {"ok": false, "code": "ERR_CHARACTER_LIMIT", "error": "Maximum characters per account reached."}

		var dup_rows := store.query_rows("SELECT id FROM characters WHERE name_norm = ?;", [norm_name])
		if not dup_rows.is_empty():
			return {"ok": false, "code": "ERR_CHARACTER_NAME_TAKEN", "error": "Character name is already taken."}

		var ins_char := store.execute(
			"""INSERT INTO characters
			(account_id, name, name_norm, shard_id, current_city_id, cash_cents, bank_cents,
			career_id, career_rank_key, influence_state_json, appearance_json, created_at, updated_at)
			VALUES (?, ?, ?, ?, ?, 0, 0, '', '', '{}', ?, ?, ?);""",
			[account_id, clean_name, norm_name, clean_shard, clean_city, appearance_json, ts, ts]
		)
		if not ins_char:
			return {"ok": false, "error": store.get_last_error()}

		var id_rows := store.query_rows("SELECT id FROM characters WHERE name_norm = ?;", [norm_name])
		if id_rows.is_empty():
			return {"ok": false, "error": "Failed reading created character ID."}
		var char_id := int(id_rows[0]["id"])

		# Every character carries persistent state entries for both Oakland and Chicago within its official shard.
		for city_id: String in WorldTopology.CITIES_PER_SHARD:
			var ins_city := store.execute(
				"""INSERT INTO character_city_states
				(character_id, city_id, heat_level, reputation_score, pos_x, pos_y, pos_z, city_data_json, updated_at)
				VALUES (?, ?, 0, 0, 0.0, 0.0, 0.0, '{}', ?);""",
				[char_id, city_id, ts]
			)
			if not ins_city:
				return {"ok": false, "error": store.get_last_error()}

		return get_character_snapshot_in_tx(store, char_id)
	, request_id)


func list_characters(account_id: int) -> Dictionary:
	if _persistence == null or not _persistence.is_ready():
		return {"ok": false, "error": "Gateway persistence is not ready."}

	var res := _persistence.query_rows(
		"""SELECT id, account_id, name, shard_id, current_city_id, cash_cents, bank_cents,
		career_id, career_rank_key, created_at, updated_at
		FROM characters WHERE account_id = ? ORDER BY id ASC;""",
		[account_id]
	)
	if not res.get("ok", false):
		return res
	return {"ok": true, "characters": res["rows"]}


func get_character_snapshot(character_id: int) -> Dictionary:
	if _persistence == null or not _persistence.is_ready():
		return {"ok": false, "error": "Gateway persistence is not ready."}
	return _persistence.execute_write("read_character_snapshot", func(store: SQLiteGatewayStore) -> Dictionary:
		return get_character_snapshot_in_tx(store, character_id)
	)


func commit_character_checkpoint(
	character_id: int,
	lease_id: String,
	city_id: String,
	patch: Dictionary,
	now_ts: int = -1,
	request_id: String = ""
) -> Dictionary:
	if _persistence == null or not _persistence.is_ready():
		return {"ok": false, "error": "Gateway persistence is not ready."}

	var ts := now_ts if now_ts >= 0 else int(Time.get_unix_time_from_system())
	var clean_lease := lease_id.strip_edges()
	var clean_city := city_id.strip_edges()

	return _persistence.execute_write("commit_character_checkpoint", func(store: SQLiteGatewayStore) -> Dictionary:
		var lease_rows := store.query_rows(
			"SELECT shard_id, city_id, state, expires_at FROM session_leases WHERE character_id = ? AND lease_id = ?;",
			[character_id, clean_lease]
		)
		if lease_rows.is_empty():
			return {"ok": false, "code": "ERR_INVALID_LEASE", "error": "Active session lease not found."}

		var lease: Dictionary = lease_rows[0]
		if String(lease["state"]) != "active":
			return {"ok": false, "code": "ERR_LEASE_NOT_ACTIVE", "error": "Session lease is not active."}
		if String(lease["city_id"]) != clean_city:
			return {"ok": false, "code": "ERR_CITY_MISMATCH", "error": "Session lease belongs to a different city."}
		if int(lease["expires_at"]) <= ts:
			return {"ok": false, "code": "ERR_LEASE_EXPIRED", "error": "Session lease has expired."}

		return apply_checkpoint_in_tx(
			store,
			character_id,
			String(lease["shard_id"]),
			clean_city,
			patch,
			ts,
			request_id
		)
	, request_id)
