## Headless interaction test for the player InteractionComponent and the
## Interactable contract.
##   godot --headless --path . res://tools/interaction_test.tscn
## Covers focus on a target, prompt text, interaction, locked targets, losing
## focus when looking away and reacting when focus returns. Exits non-zero on
## any failed check.
extends Node

const LEVEL := "res://src/levels/test_world.tscn"
## Frames to let physics, the ray and focus settle between stages.
const SETTLE_FRAMES := 10

var _level: Node3D
var _player: Player
var _target: SimpleInteractable
var _stage: int = 0
var _wait: int = SETTLE_FRAMES
var _failures: Array[String] = []
var _focus_events: int = 0
var _interact_events: int = 0


func _ready() -> void:
	_level = (load(LEVEL) as PackedScene).instantiate() as Node3D
	add_child(_level)

	_player = _level.get_node_or_null("Player") as Player
	_target = _level.get_node_or_null("TestInteractable") as SimpleInteractable
	if _player == null or _target == null:
		_fail("test world is missing the Player or the TestInteractable")
		_finish()
		return
	if _player.interaction == null:
		_fail("player has no interaction component")
		_finish()
		return

	_player.interaction.focus_changed.connect(_on_focus_changed)
	_player.interaction.interacted.connect(_on_interacted)


func _physics_process(_delta: float) -> void:
	if _player == null or _target == null:
		return
	if _wait > 0:
		_wait -= 1
		return

	match _stage:
		0:
			_stage_focus_and_interact()
		1:
			_stage_locked()
		2:
			_stage_unlocked()
		3:
			_stage_looking_away()
		4:
			_stage_focus_returns()


func _stage_focus_and_interact() -> void:
	_check(_player.interaction.focused == _target, "the ray focuses the interactable")
	_check(_player.interaction.get_prompt() == "Inspect", "the prompt comes from the target")
	_check(_focus_events > 0, "focus_changed was emitted")
	_check(_player.interaction.try_interact(), "try_interact() succeeds on the focused target")
	_check(_target.activation_count == 1, "the target recorded one interaction")
	_check(_interact_events == 1, "interacted was emitted once")
	_target.locked = true
	_next()


func _stage_locked() -> void:
	_check(_player.interaction.focused == null, "a locked target is not focused")
	_check(not _player.interaction.try_interact(), "a locked target refuses interaction")
	_check(_target.activation_count == 1, "a refused interaction changes nothing")
	_target.locked = false
	_next()


func _stage_unlocked() -> void:
	_check(_player.interaction.focused == _target, "focus returns once unlocked")
	_player.rotation.y = PI
	_next()


func _stage_looking_away() -> void:
	_check(_player.interaction.focused == null, "looking away clears the focus")
	_check(not _player.interaction.try_interact(), "interacting with no target fails")
	_player.rotation.y = 0.0
	_next()


func _stage_focus_returns() -> void:
	_check(_player.interaction.focused == _target, "focus returns when looking back")
	_finish()


func _next() -> void:
	_stage += 1
	_wait = SETTLE_FRAMES


func _on_focus_changed(_target_now: Interactable, _prompt: String) -> void:
	_focus_events += 1


func _on_interacted(_target_now: Interactable) -> void:
	_interact_events += 1


func _check(condition: bool, label: String) -> void:
	print("  ", "ok   " if condition else "FAIL ", label)
	if not condition:
		_failures.append(label)


func _fail(label: String) -> void:
	_failures.append(label)


func _finish() -> void:
	if _failures.is_empty():
		print("INTERACTION TEST PASSED")
		get_tree().quit(0)
	else:
		for failure in _failures:
			printerr("INTERACTION TEST FAILED: ", failure)
		get_tree().quit(1)
