class_name PlayerMovementSpec
extends RefCounted
## Pure shared specification for player character collision proportions, locomotion physics,
## and third-person camera constraints. Safe for both headless simulation and client scenes.

# Humanoid capsule collision proportions (meters)
const CAPSULE_RADIUS: float = 0.36
const CAPSULE_HEIGHT: float = 1.76
const COLLISION_LAYER_PLAYER: int = 2
const COLLISION_MASK_WORLD: int = 1

# Locomotion speeds & physics (meters / seconds)
const WALK_SPEED: float = 4.4
const SPRINT_SPEED: float = 7.6
const JUMP_VELOCITY: float = 6.6
const GRAVITY: float = 18.0
const COYOTE_TIME_S: float = 0.08

const GROUND_ACCELERATION: float = 18.0
const GROUND_DECELERATION: float = 22.0
const AIR_ACCELERATION: float = 7.5
const AIR_DECELERATION: float = 2.0
const TURN_SPEED: float = 11.0

# Slope, curb, and step handling
const MAX_SLOPE_ANGLE_DEG: float = 46.0
const FLOOR_SNAP_LENGTH_M: float = 0.24
const MAX_STEP_HEIGHT_M: float = 0.26
const STEP_SMOOTH_SPEED: float = 18.0

# Third-person SpringArm3D camera defaults & clamps
const CAMERA_PIVOT_HEIGHT_M: float = 1.60
const CAMERA_DEFAULT_DISTANCE_M: float = 4.4
const CAMERA_MIN_DISTANCE_M: float = 2.2
const CAMERA_MAX_DISTANCE_M: float = 7.5
const CAMERA_ZOOM_STEP_M: float = 0.55
const CAMERA_COLLISION_MARGIN_M: float = 0.22

const CAMERA_DEFAULT_PITCH_DEG: float = -14.0
const CAMERA_MIN_PITCH_DEG: float = -70.0
const CAMERA_MAX_PITCH_DEG: float = 28.0
const CAMERA_DEFAULT_SENSITIVITY: float = 0.0026
const CAMERA_CONTROLLER_LOOK_DEG_PER_SEC: float = 135.0
const CAMERA_ROTATION_SMOOTHING: float = 18.0
const CAMERA_FOLLOW_SMOOTHING: float = 20.0
const CAMERA_DISTANCE_SMOOTHING: float = 12.0

# Action names matching project.godot [input]
const ACTION_MOVE_FORWARD: StringName = &"move_forward"
const ACTION_MOVE_BACKWARD: StringName = &"move_backward"
const ACTION_MOVE_LEFT: StringName = &"move_left"
const ACTION_MOVE_RIGHT: StringName = &"move_right"
const ACTION_SPRINT: StringName = &"sprint"
const ACTION_JUMP: StringName = &"jump"
const ACTION_CAMERA_LOOK_LEFT: StringName = &"camera_look_left"
const ACTION_CAMERA_LOOK_RIGHT: StringName = &"camera_look_right"
const ACTION_CAMERA_LOOK_UP: StringName = &"camera_look_up"
const ACTION_CAMERA_LOOK_DOWN: StringName = &"camera_look_down"
const ACTION_CAMERA_ORBIT: StringName = &"camera_orbit"
const ACTION_CAMERA_ZOOM_IN: StringName = &"camera_zoom_in"
const ACTION_CAMERA_ZOOM_OUT: StringName = &"camera_zoom_out"
const ACTION_CAMERA_RESET: StringName = &"camera_reset"


static func get_required_actions() -> PackedStringArray:
	return PackedStringArray([
		String(ACTION_MOVE_FORWARD),
		String(ACTION_MOVE_BACKWARD),
		String(ACTION_MOVE_LEFT),
		String(ACTION_MOVE_RIGHT),
		String(ACTION_SPRINT),
		String(ACTION_JUMP),
		String(ACTION_CAMERA_LOOK_LEFT),
		String(ACTION_CAMERA_LOOK_RIGHT),
		String(ACTION_CAMERA_LOOK_UP),
		String(ACTION_CAMERA_LOOK_DOWN),
		String(ACTION_CAMERA_ORBIT),
		String(ACTION_CAMERA_ZOOM_IN),
		String(ACTION_CAMERA_ZOOM_OUT),
		String(ACTION_CAMERA_RESET)
	])
