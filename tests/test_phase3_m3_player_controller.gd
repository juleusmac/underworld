extends SceneTree
## Automated verification suite for Phase 3 Milestone 3: Third-Person Player Controller & Camera.
## Validates player scene architecture, input actions, gravity, walk/sprint/jump,
## camera-relative motion, curb/step-up on Oakland sidewalks, building & boundary collision,
## SpringArm3D wall collision avoidance, and strict separation from official online entry.

var _failures: Array[String] = []


func _init() -> void:
	call_deferred("_run")


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)
		printerr("FAIL: %s" % msg)


func _free_node(node: Node) -> void:
	if node != null and is_instance_valid(node):
		if node.get_parent() != null:
			node.get_parent().remove_child(node)
		node.free()


func _release_all_actions() -> void:
	for act: String in PlayerMovementSpec.get_required_actions():
		Input.action_release(act)


func _step_physics(frames: int) -> void:
	for _i: int in range(frames):
		await physics_frame


func _run() -> void:
	print("=== Test Phase 3 Milestone 3: Third-Person Player Controller & Camera ===")

	# 1. Input actions exist and accept device=0 hardware inputs
	for act: String in PlayerMovementSpec.get_required_actions():
		_assert(InputMap.has_action(act), "Missing required InputMap action: %s" % act)

	var test_w := InputEventKey.new()
	test_w.device = 0
	test_w.physical_keycode = KEY_W
	test_w.pressed = true
	_assert(InputMap.event_is_action(test_w, "move_forward"), "Hardware W key (device=0) must trigger move_forward")

	var test_rmb := InputEventMouseButton.new()
	test_rmb.device = 0
	test_rmb.button_index = MOUSE_BUTTON_RIGHT
	test_rmb.pressed = true
	_assert(InputMap.event_is_action(test_rmb, "camera_orbit"), "Hardware Right Mouse Button (device=0) must trigger camera_orbit")

	# 2. Load player.tscn & verify exact hierarchy + node types
	var player_packed := load("res://scenes/player/player.tscn") as PackedScene
	_assert(player_packed != null, "res://scenes/player/player.tscn must load")
	var player := player_packed.instantiate() as PlayerController
	_assert(player != null and player is CharacterBody3D, "Player root must be PlayerController extending CharacterBody3D")

	var col_shape := player.get_node_or_null("CollisionShape3D") as CollisionShape3D
	_assert(col_shape != null and col_shape.shape is CapsuleShape3D, "Player must have CapsuleShape3D CollisionShape3D")
	if col_shape != null and col_shape.shape is CapsuleShape3D:
		var cap := col_shape.shape as CapsuleShape3D
		_assert(is_equal_approx(cap.radius, PlayerMovementSpec.CAPSULE_RADIUS), "Capsule radius must match spec")
		_assert(is_equal_approx(cap.height, PlayerMovementSpec.CAPSULE_HEIGHT), "Capsule height must match spec")

	var visual_root := player.get_node_or_null("VisualRoot") as PlayerVisualRig
	_assert(visual_root != null, "Player must have separated VisualRoot (PlayerVisualRig)")
	var cam_pivot := player.get_node_or_null("CameraPivot") as PlayerCameraRig
	var spring_arm := player.get_node_or_null("CameraPivot/SpringArm3D") as SpringArm3D
	var cam := player.get_node_or_null("CameraPivot/SpringArm3D/Camera3D") as Camera3D
	_assert(cam_pivot != null and spring_arm != null and cam != null, "Player must have CameraPivot -> SpringArm3D -> Camera3D")
	if spring_arm != null:
		_assert(spring_arm.shape is SphereShape3D, "SpringArm3D must use SphereShape3D margin to avoid wall clipping")

	# 3. Mount Oakland shared collision shell + Player into SceneTree physics world
	var col_packed := load("res://scenes/world/oakland/oakland_block_collision.tscn") as PackedScene
	var col_shell := col_packed.instantiate() as Node3D
	_assert(col_shell != null, "Oakland collision shell must instantiate")
	root.add_child(col_shell)
	root.add_child(player)
	player.teleport_to_spawn(OaklandBlockSpec.DEFAULT_SPAWN_POS, 0.0)
	await _step_physics(2)

	# 4. Gravity & Grounded detection at DefaultSpawn (0, 0.5, 0 -> lands at y ~ 0.0)
	await _step_physics(40)
	_assert(player.is_on_floor(), "Player must settle onto floor under gravity from DefaultSpawn")
	_assert(absf(player.global_position.y - OaklandBlockSpec.ROAD_TOP_Y) < 0.04, "Player must rest cleanly on roadway y=0.0, got %.3f" % player.global_position.y)

	# 5. Walk movement, acceleration, character rotation, and deceleration
	var start_z := player.global_position.z
	Input.action_press("move_forward")
	await _step_physics(32)
	var walk_measured_speed := player.get_horizontal_speed()
	var walk_end_z := player.global_position.z
	_assert(walk_end_z < start_z - 1.2, "Walking forward must advance player along -Z (start=%.2f, end=%.2f)" % [start_z, walk_end_z])
	_assert(walk_measured_speed > player.walk_speed * 0.85 and walk_measured_speed <= player.walk_speed + 0.15, "Walk speed should settle near walk_speed (%.2f), got %.2f" % [player.walk_speed, walk_measured_speed])
	Input.action_release("move_forward")
	await _step_physics(25)
	_assert(player.get_horizontal_speed() < 0.25, "Releasing movement must smoothly decelerate toward rest, got %.2f" % player.get_horizontal_speed())

	# 6. Sprint speed exceeds walk speed
	player.teleport_to_spawn(Vector3(0.0, 0.05, 10.0), 0.0)
	await _step_physics(8)
	Input.action_press("move_forward")
	Input.action_press("sprint")
	await _step_physics(35)
	var sprint_measured_speed := player.get_horizontal_speed()
	_assert(player.is_sprinting(), "is_sprinting() should report true while holding sprint + move")
	_assert(sprint_measured_speed > player.walk_speed * 1.4, "Sprint speed (%.2f) must significantly exceed walk speed (%.2f)" % [sprint_measured_speed, player.walk_speed])
	Input.action_release("sprint")
	Input.action_release("move_forward")
	await _step_physics(25)

	# 7. Jump & landing
	_assert(player.is_on_floor(), "Player must be grounded prior to jump test")
	var pre_jump_y := player.global_position.y
	Input.action_press("jump")
	await _step_physics(2)
	Input.action_release("jump")
	var peak_y := pre_jump_y
	for _j: int in range(55):
		await physics_frame
		peak_y = maxf(peak_y, player.global_position.y)
	_assert(peak_y > pre_jump_y + 0.65, "Jump peak %.3f must lift noticeably above floor %.3f" % [peak_y, pre_jump_y])
	_assert(player.is_on_floor(), "Player must land cleanly after jump")

	# 8. Slope / Curb Step-Up: Walk East (+X) off 1929 GAME ST. (y=0.0) onto NE_Sidewalk (y=0.18 at x=6.0) along clear z=-8.0 corridor
	player.teleport_to_spawn(Vector3(2.0, 0.05, -8.0), 0.0)
	await _step_physics(10)
	Input.action_press("move_right")
	await _step_physics(85)
	Input.action_release("move_right")
	await _step_physics(15)
	_assert(player.global_position.x > 6.8, "Walking onto 0.18m sidewalk curb must succeed cleanly (x=%.2f)" % player.global_position.x)
	_assert(absf(player.global_position.y - OaklandBlockSpec.SIDEWALK_TOP_Y) < 0.04, "Player on NE_Sidewalk must rest at y=0.18, got %.3f" % player.global_position.y)
	# Verify VisualRoot rotated smoothly toward +X (-PI/2)
	var visual_fwd_x := (-visual_root.global_transform.basis.z).x
	_assert(visual_fwd_x > 0.75, "VisualRoot must rotate toward East (+X) movement direction (fwd.x=%.2f)" % visual_fwd_x)

	# 9. Building solid collision: Walk straight East into ApothecaryCorner_NE (west wall at x=12.0, z=-36.5)
	player.teleport_to_spawn(Vector3(9.0, 0.22, -36.5), 0.0)
	await _step_physics(8)
	Input.action_press("move_right")
	Input.action_press("sprint")
	await _step_physics(60)
	_assert(player.global_position.x < 11.9, "Building wall at x=12.0 must block player (x=%.2f)" % player.global_position.x)
	_assert(player.is_on_wall(), "Pushing into building wall must report is_on_wall()")
	Input.action_release("sprint")
	Input.action_release("move_right")
	await _step_physics(10)

	# 10. World boundary containment: Sprint North toward NorthWall (z = -60.0)
	player.teleport_to_spawn(Vector3(0.0, 0.1, -55.0), 0.0)
	await _step_physics(8)
	Input.action_press("move_forward")
	Input.action_press("sprint")
	await _step_physics(65)
	Input.action_release("sprint")
	Input.action_release("move_forward")
	_assert(OaklandBlockSpec.is_position_within_block(player.global_position), "Player must remain strictly inside block boundaries (pos=%s)" % [player.global_position])
	_assert(player.global_position.z >= -60.0, "North boundary wall must prevent leaving block (z=%.2f)" % player.global_position.z)

	# 11. Camera rotation, camera-relative movement, SpringArm3D collision avoidance, and reset
	player.teleport_to_spawn(Vector3(0.0, 0.1, 0.0), 0.0)
	await _step_physics(10)
	var yaw_before := cam_pivot.get_camera_yaw()
	Input.action_press("camera_look_right")
	await _step_physics(25)
	Input.action_release("camera_look_right")
	await _step_physics(12)
	var yaw_after := cam_pivot.get_camera_yaw()
	_assert(absf(yaw_after - yaw_before) > 0.25, "Camera look input must smoothly rotate CameraPivot yaw (before=%.2f, after=%.2f)" % [yaw_before, yaw_after])

	# Move forward along rotated camera heading (-Z rotated by yaw_after)
	var before_cam_rel := player.global_position
	Input.action_press("move_forward")
	await _step_physics(28)
	Input.action_release("move_forward")
	var disp := player.global_position - before_cam_rel
	_assert(disp.x > 0.5, "After rotating camera right (negative yaw), camera-relative forward must move East (+X), disp=%s" % [disp])

	# Pitch clamping check
	cam_pivot.apply_look_delta(0.0, 20000.0)
	await _step_physics(12)
	_assert(cam_pivot.get_camera_pitch() <= deg_to_rad(cam_pivot.max_pitch_deg) + 0.02, "Camera pitch must clamp to max_pitch_deg")
	cam_pivot.apply_look_delta(0.0, -40000.0)
	await _step_physics(12)
	_assert(cam_pivot.get_camera_pitch() >= deg_to_rad(cam_pivot.min_pitch_deg) - 0.02, "Camera pitch must clamp to min_pitch_deg")

	# SpringArm3D wall collision avoidance near ApothecaryCorner_NE (wall at x=12.0)
	player.teleport_to_spawn(Vector3(11.1, 0.22, -36.5), PI * 0.5) # yaw = +90 deg -> CameraPivot +Z points +X (toward building at x=12.0!)
	await _step_physics(18)
	_assert(cam.global_position.x < 12.05, "SpringArm3D must prevent Camera3D from clipping through building wall at x=12.0 (cam.x=%.2f)" % cam.global_position.x)
	_assert(cam_pivot.get_effective_arm_length() < spring_arm.spring_length - 0.5, "SpringArm3D must shorten against building wall")

	cam_pivot.reset_camera()
	await _step_physics(15)
	_assert(absf(cam_pivot.get_camera_pitch() - deg_to_rad(cam_pivot.default_pitch_deg)) < 0.08, "reset_camera must restore default pitch")

	_release_all_actions()
	_free_node(player)
	_free_node(col_shell)

	# 12. Verify oakland_dev_preview.tscn integration + online main.tscn isolation
	var prev_packed := load("res://scenes/world/oakland/oakland_dev_preview.tscn") as PackedScene
	_assert(prev_packed != null, "oakland_dev_preview.tscn must load")
	var prev_inst := prev_packed.instantiate() as Node3D
	_assert(prev_inst != null and prev_inst is OaklandDevPreviewController, "Preview root must use OaklandDevPreviewController")
	if prev_inst != null:
		root.add_child(prev_inst)
		await _step_physics(2)
		var prev_player := prev_inst.get_node_or_null("Player") as PlayerController
		_assert(prev_player != null, "Preview must contain Player instance")
		var prev_freecam := prev_inst.get_node_or_null("DevPreviewCamera") as OaklandDevPreviewCamera
		_assert(prev_freecam != null and not prev_freecam.current, "DevPreviewCamera must start inactive so third-person Camera3D is active")
		if prev_player != null:
			_assert(is_equal_approx(prev_player.global_position.x, OaklandBlockSpec.DEFAULT_SPAWN_POS.x) and is_equal_approx(prev_player.global_position.z, OaklandBlockSpec.DEFAULT_SPAWN_POS.z), "Preview Player must spawn at DefaultSpawn XZ")
			_assert(prev_player.get_camera_rig() != null and prev_player.get_camera_rig().get_camera().current, "Preview Player Camera3D must be active on startup")
	_free_node(prev_inst)

	var main_txt := FileAccess.get_file_as_string("res://scenes/boot/main.tscn")
	var app_txt := FileAccess.get_file_as_string("res://scripts/client/client_app.gd")
	_assert(main_txt.find("oakland_dev_preview") == -1 and main_txt.find("player.tscn") == -1, "main.tscn must stay strictly online-only")
	_assert(app_txt.find("oakland_dev_preview") == -1 and app_txt.find("player.tscn") == -1, "client_app.gd must stay strictly online-only")

	await process_frame

	if _failures.is_empty():
		print("PASS: All Phase 3 Milestone 3 player controller & camera checks passed!")
		quit(0)
	else:
		printerr("FAIL COUNT: %d" % _failures.size())
		quit(1)
