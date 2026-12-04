class_name PlayerVisualRig
extends Node3D
## Strictly visual-only character presentation node separated from physics & input.
## Drives procedural prototype stride/idle/jump animation and smooth curb step compensation.

@export var step_smooth_speed: float = PlayerMovementSpec.STEP_SMOOTH_SPEED
@export var stride_frequency: float = 2.1

var _stride_phase: float = 0.0
var _step_y_offset: float = 0.0

var _torso_pivot: Node3D
var _head_pivot: Node3D
var _left_leg_pivot: Node3D
var _right_leg_pivot: Node3D
var _left_arm_pivot: Node3D
var _right_arm_pivot: Node3D


func _ready() -> void:
	_torso_pivot = get_node_or_null("TorsoPivot") as Node3D
	_head_pivot = get_node_or_null("TorsoPivot/HeadPivot") as Node3D
	_left_leg_pivot = get_node_or_null("LeftLegPivot") as Node3D
	_right_leg_pivot = get_node_or_null("RightLegPivot") as Node3D
	_left_arm_pivot = get_node_or_null("TorsoPivot/LeftArmPivot") as Node3D
	_right_arm_pivot = get_node_or_null("TorsoPivot/RightArmPivot") as Node3D


func apply_step_offset(delta_y: float) -> void:
	_step_y_offset = clampf(_step_y_offset - delta_y, -0.5, 0.5)
	position.y = _step_y_offset


func update_locomotion(
	horizontal_speed: float,
	walk_speed: float,
	sprint_speed: float,
	vertical_velocity: float,
	grounded: bool,
	is_sprinting: bool,
	delta: float
) -> void:
	# Smooth visual step offset back to 0 so curbs look fluid
	_step_y_offset = move_toward(_step_y_offset, 0.0, step_smooth_speed * maxf(delta, 0.001))
	position.y = _step_y_offset

	var move_ratio := clampf(horizontal_speed / maxf(walk_speed, 0.1), 0.0, sprint_speed / maxf(walk_speed, 0.1))
	var settle_alpha := 1.0 - exp(-12.0 * delta)

	if not grounded:
		var air_lean := clampf(-vertical_velocity * 0.018, -0.14, 0.14)
		_set_pose(0.32 + air_lean, -0.22, -0.35, 0.35, 0.08, settle_alpha)
		return

	if move_ratio > 0.05:
		var cycle_speed := stride_frequency * (1.55 if is_sprinting else 1.0) * TAU * clampf(move_ratio, 0.35, 1.8)
		_stride_phase = fmod(_stride_phase + delta * cycle_speed, TAU)
		var swing_amp := (0.64 if is_sprinting else 0.42) * clampf(move_ratio, 0.2, 1.2)
		var arm_amp := swing_amp * 0.85
		var torso_lean := -0.10 if is_sprinting else -0.04
		var leg_l := sin(_stride_phase) * swing_amp
		var leg_r := -leg_l
		var arm_l := -sin(_stride_phase) * arm_amp
		var arm_r := -arm_l
		_set_pose(leg_l, leg_r, arm_l, arm_r, torso_lean, settle_alpha)
	else:
		_stride_phase = fmod(_stride_phase + delta * 1.4, TAU)
		var breath := sin(_stride_phase) * 0.012
		_set_pose(0.0, 0.0, breath, -breath, 0.0, settle_alpha)


func _set_pose(
	leg_l: float,
	leg_r: float,
	arm_l: float,
	arm_r: float,
	torso_lean: float,
	alpha: float
) -> void:
	if _left_leg_pivot != null:
		_left_leg_pivot.rotation.x = lerpf(_left_leg_pivot.rotation.x, leg_l, alpha)
	if _right_leg_pivot != null:
		_right_leg_pivot.rotation.x = lerpf(_right_leg_pivot.rotation.x, leg_r, alpha)
	if _left_arm_pivot != null:
		_left_arm_pivot.rotation.x = lerpf(_left_arm_pivot.rotation.x, arm_l, alpha)
	if _right_arm_pivot != null:
		_right_arm_pivot.rotation.x = lerpf(_right_arm_pivot.rotation.x, arm_r, alpha)
	if _torso_pivot != null:
		_torso_pivot.rotation.x = lerpf(_torso_pivot.rotation.x, torso_lean, alpha)
	if _head_pivot != null:
		_head_pivot.rotation.x = lerpf(_head_pivot.rotation.x, -torso_lean * 0.7, alpha)
