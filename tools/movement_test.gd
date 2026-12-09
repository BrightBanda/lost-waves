## Headless movement and camera test for the first-person controller.
##   godot --headless --path . res://tools/movement_test.tscn
## Covers walk, sprint, jump, crouch, low-ceiling headroom, mouse look, pitch
## clamping, sensitivity and head bob. Exits non-zero on any failed check.
extends Node

const LEVEL := "res://src/levels/playground.tscn"
const SETTLE_FRAMES := 30
const ACTION_FRAMES := 60
const STOP_FRAMES := 30
const JUMP_MAX_FRAMES := 120
const CROUCH_FRAMES := 30
const HEADROOM_TUNNEL := Vector3(0, 0.1, -12)
const OPEN_GROUND := Vector3(0, 0.1, 0)
const ACTIONS: Array[String] = [
	"move_left", "move_right", "move_forward", "move_backward",
	"jump", "sprint", "crouch", "pause",
]

var _level: Node3D
var _player: Player
var _scenarios: Array[Callable] = []
var _index: int = -1
var _frame: int = 0
var _failures: Array[String] = []

var _walk_start := Vector3.ZERO
var _walk_distance: float = 0.0
var _sprint_distance: float = 0.0
var _camera_min_y: float = 0.0
var _camera_max_y: float = 0.0
var _jump_start_y: float = 0.0
var _jump_peak: float = 0.0
var _saw_rising: bool = false


func _ready() -> void:
	_level = (load(LEVEL) as PackedScene).instantiate() as Node3D
	add_child(_level)
	_player = _level.get_node("Player") as Player
	if _player == null:
		printerr("MOVEMENT TEST FAILED: the level has no Player")
		get_tree().quit(1)
		return

	_scenarios = [
		_scenario_actions,
		_scenario_settle,
		_scenario_walk,
		_scenario_stop,
		_scenario_sprint,
		_scenario_stop,
		_scenario_jump,
		_scenario_stop,
		_scenario_crouch,
		_scenario_headroom,
		_scenario_mouse_look,
	]


func _physics_process(_delta: float) -> void:
	if _index < 0:
		_advance()
		return
	if _scenarios[_index].call():
		_advance()


func _advance() -> void:
	_release_all()
	_index += 1
	_frame = 0
	if _index >= _scenarios.size():
		_finish()
		return
	if _scenarios[_index].call():
		_advance()


func _finish() -> void:
	if _failures.is_empty():
		print("MOVEMENT TEST PASSED")
		get_tree().quit(0)
	else:
		for failure in _failures:
			printerr("MOVEMENT TEST FAILED: ", failure)
		get_tree().quit(1)


func _tick() -> int:
	_frame += 1
	return _frame


func _release_all() -> void:
	for action in ACTIONS:
		Input.action_release(action)


func _check(condition: bool, label: String) -> void:
	print("  ", "ok   " if condition else "FAIL ", label)
	if not condition:
		_failures.append(label)


func _flat_distance(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _capsule() -> CapsuleShape3D:
	return _player.collision.shape as CapsuleShape3D


func _horizontal_speed() -> float:
	return Vector2(_player.velocity.x, _player.velocity.z).length()


# --- scenarios --------------------------------------------------------------

func _scenario_actions() -> bool:
	_tick()
	for action in ACTIONS:
		_check(InputMap.has_action(action), "input action '%s' exists" % action)
	_check(_player.data != null, "movement data is assigned")
	_check(_player.camera != null, "camera component exists")
	return true


func _scenario_settle() -> bool:
	_tick()
	if _frame < SETTLE_FRAMES:
		return false

	_check(_player.is_on_floor(), "player is on the floor")
	_check(_player.state_machine.current_state != null, "state machine started")
	if _player.state_machine.current_state:
		_check(_player.state_machine.current_state.name == "Idle", "starts in Idle")
	_check(_player.camera.camera.current, "camera is current")
	_check(
		absf(_player.camera.position.y - _player.camera.stand_eye_height) < 0.02,
		"camera starts at standing eye height"
	)
	var capsule := _capsule()
	_check(capsule != null, "collision capsule exists")
	if capsule:
		_check(
			is_equal_approx(capsule.height, _player.data.stand_height),
			"capsule starts at standing height"
		)
	return true


func _scenario_walk() -> bool:
	_tick()
	if _frame == 1:
		_walk_start = _player.global_position
		_camera_min_y = _player.camera.position.y
		_camera_max_y = _player.camera.position.y
		Input.action_press("move_forward")
		return false

	_camera_min_y = minf(_camera_min_y, _player.camera.position.y)
	_camera_max_y = maxf(_camera_max_y, _player.camera.position.y)
	if _frame < ACTION_FRAMES:
		return false

	_walk_distance = _flat_distance(_walk_start, _player.global_position)
	var speed := _horizontal_speed()
	_check(_walk_distance > 2.5, "walk moves the body (%.2f m)" % _walk_distance)
	_check(
		speed > _player.data.walk_speed - 0.8 and speed < _player.data.walk_speed + 0.8,
		"walk speed is %.2f m/s" % speed
	)
	_check(not _player.is_sprinting, "walking does not sprint")
	_check(_player.camera.camera.fov < _player.camera.sprint_fov - 1.0, "walking keeps the normal fov")
	_check(_camera_max_y - _camera_min_y > 0.005, "head bob moves the camera while walking")
	return true


func _scenario_stop() -> bool:
	_tick()
	if _frame < STOP_FRAMES:
		return false

	_check(_horizontal_speed() < 0.1, "releasing input stops the body")
	_check(_player.state_machine.current_state.name == "Idle", "returns to Idle")
	return true


func _scenario_sprint() -> bool:
	_tick()
	if _frame == 1:
		_walk_start = _player.global_position
		Input.action_press("move_forward")
		Input.action_press("sprint")
		return false

	if _frame < ACTION_FRAMES:
		return false

	_sprint_distance = _flat_distance(_walk_start, _player.global_position)
	var speed := _horizontal_speed()
	_check(_player.is_sprinting, "holding sprint and forward sets the sprint flag")
	_check(speed > _player.data.walk_speed + 0.8, "sprint is faster (%.2f m/s)" % speed)
	_check(_sprint_distance > _walk_distance, "sprint covers more ground than a walk")
	_check(
		_player.camera.camera.fov > _player.camera.default_fov + 3.0,
		"sprint widens the fov (%.1f)" % _player.camera.camera.fov
	)
	return true


func _scenario_jump() -> bool:
	_tick()
	if _frame == 1:
		_jump_start_y = _player.global_position.y
		_jump_peak = _jump_start_y
		_saw_rising = false
		Input.action_press("jump")
		return false

	_jump_peak = maxf(_jump_peak, _player.global_position.y)
	if _player.velocity.y > 0.0:
		_saw_rising = true

	if _frame == 15:
		Input.action_release("jump")

	if _player.is_on_floor() and _frame > 15:
		_check(_saw_rising, "jump moves the body upward")
		_check(_jump_peak - _jump_start_y > 0.6, "jump clears %.2f m" % (_jump_peak - _jump_start_y))
		return true

	if _frame > JUMP_MAX_FRAMES:
		_check(false, "jump lands within %d frames" % JUMP_MAX_FRAMES)
		return true
	return false


func _scenario_crouch() -> bool:
	_tick()
	if _frame == 1:
		Input.action_press("crouch")
		return false

	if _frame < CROUCH_FRAMES:
		return false

	if _frame == CROUCH_FRAMES:
		_check(_player.is_crouched, "crouch action crouches")
		var capsule := _capsule()
		if capsule:
			_check(
				is_equal_approx(capsule.height, _player.data.crouch_height),
				"capsule shrinks while crouched (%.2f)" % capsule.height
			)
		_check(
			absf(_player.camera.position.y - _player.camera.crouch_eye_height) < 0.06,
			"camera lowers while crouched"
		)
		Input.action_release("crouch")

	if _frame < CROUCH_FRAMES * 2:
		return false

	_check(not _player.is_crouched, "releasing crouch stands back up")
	var capsule := _capsule()
	if capsule:
		_check(
			is_equal_approx(capsule.height, _player.data.stand_height),
			"capsule restores standing height"
		)
	_check(
		absf(_player.camera.position.y - _player.camera.stand_eye_height) < 0.06,
		"camera returns to standing eye height"
	)
	return true


func _scenario_headroom() -> bool:
	_tick()
	if _frame == 1:
		Input.action_press("crouch")
		_player.global_position = HEADROOM_TUNNEL
		_player.velocity = Vector3.ZERO
		return false

	if _frame == 15:
		Input.action_release("crouch")

	if _frame < 40:
		return false

	if _frame == 40:
		_check(_player.is_crouched, "cannot stand up under the low ceiling")
		var capsule := _capsule()
		if capsule:
			_check(
				is_equal_approx(capsule.height, _player.data.crouch_height),
				"capsule stays crouched under the ceiling"
			)
		_player.global_position = OPEN_GROUND
		_player.velocity = Vector3.ZERO

	if _frame < 70:
		return false

	_check(not _player.is_crouched, "stands once clear of the ceiling")
	var capsule := _capsule()
	if capsule:
		_check(
			is_equal_approx(capsule.height, _player.data.stand_height),
			"capsule restores in the open"
		)
	return true


func _scenario_mouse_look() -> bool:
	_tick()

	var start_yaw := _player.rotation.y
	_player.camera.look(Vector2(100.0, 0.0))
	var expected_yaw := -deg_to_rad(100.0 * _player.camera.mouse_sensitivity)
	_check(
		absf(angle_difference(start_yaw, _player.rotation.y) - expected_yaw) < 0.01,
		"horizontal mouse movement turns the body"
	)

	_player.camera.look(Vector2(0.0, 10000.0))
	_check(
		absf(_player.camera.get_pitch_degrees() - _player.camera.min_pitch_degrees) < 0.01,
		"pitch clamps at the bottom"
	)
	_player.camera.look(Vector2(0.0, -100000.0))
	_check(
		absf(_player.camera.get_pitch_degrees() - _player.camera.max_pitch_degrees) < 0.01,
		"pitch clamps at the top"
	)

	var old_sensitivity := _player.camera.mouse_sensitivity
	_player.camera.set_mouse_sensitivity(0.5)
	_check(is_equal_approx(_player.camera.mouse_sensitivity, 0.5), "sensitivity can be changed")
	_player.camera.set_mouse_sensitivity(old_sensitivity)
	return true
