class_name SessionStagingScreen
extends Control
## Milestone 1 post-spawn handoff verification screen prior to Milestone 2-4 3D world loading.
## Displays sanitized Gateway/City spawn state and provides clean lease-releasing city leave.

signal left_city()

var _coordinator: ClientSessionCoordinator = null

@onready var _header_label: Label = %SessionHeaderLabel
@onready var _details_label: Label = %SessionDetailsLabel
@onready var _leave_button: Button = %LeaveCityButton


func _ready() -> void:
	theme = UnderworldTheme.build_theme()
	UnderworldTheme.style_primary_button(_leave_button)
	_leave_button.pressed.connect(_on_leave_pressed)


func set_coordinator(coordinator: ClientSessionCoordinator) -> void:
	_coordinator = coordinator


func display_spawn(spawn_payload: Dictionary) -> void:
	var ident: Dictionary = spawn_payload.get("identity", {})
	var loc: Dictionary = spawn_payload.get("location", {})
	var pos: Dictionary = loc.get("spawn_position", {})
	var st: Dictionary = spawn_payload.get("character_state", {})
	var cash_dollars := float(int(st.get("cash_cents", 0))) / 100.0
	var bank_dollars := float(int(st.get("bank_cents", 0))) / 100.0

	_header_label.text = "%s — Connected to %s (%s)" % [
		String(ident.get("name", "Unknown")),
		String(loc.get("city_id", "")).capitalize(),
		String(loc.get("shard_id", ""))
	]
	_details_label.text = (
		"Authoritative Server Session Active\n"
		+ "Character ID: %d\n" % int(ident.get("character_id", 0))
		+ "Spawn Position: (%.2f, %.2f, %.2f)\n" % [float(pos.get("x", 0.0)), float(pos.get("y", 0.5)), float(pos.get("z", 0.0))]
		+ "Cash: $%.2f   |   Bank: $%.2f\n" % [cash_dollars, bank_dollars]
		+ "Heat: %d   |   Reputation: %d\n\n" % [int(st.get("heat_level", 0)), int(st.get("reputation_score", 0))]
		+ "Milestone 1 confirms authoritative Gateway login, character select, join ticket claim, and clean lease release.\n"
		+ "Milestones 2-4 replace this staging view with the walkable 3D Oakland world."
	)


func leave_city_safely() -> Dictionary:
	if _coordinator == null:
		return {"ok": false, "code": "ERR_INVALID_STATE", "error": "Coordinator unavailable."}
	var res := _coordinator.leave_active_city()
	left_city.emit()
	return res


func _on_leave_pressed() -> void:
	leave_city_safely()
