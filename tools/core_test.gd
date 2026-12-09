## Headless test for the Phase 1 core autoloads: GameManager and EventBus.
##   godot --headless --path . res://tools/core_test.tscn
## Exits non-zero on any failed check.
extends Node

var _events: Array = []
var _failures: Array[String] = []


func _ready() -> void:
	# Pause toggles the whole tree, so keep this test running regardless.
	process_mode = Node.PROCESS_MODE_ALWAYS
	EventBus.game_state_changed.connect(_on_state_changed)
	_run()


func _run() -> void:
	_check(GameManager != null, "GameManager autoload exists")
	_check(EventBus != null, "EventBus autoload exists")
	_check(GameManager.state == GameManager.GameState.PLAYING, "starts in PLAYING")

	GameManager.pause_game()
	_check(GameManager.state == GameManager.GameState.PAUSED, "pause_game() enters PAUSED")
	_check(get_tree().paused, "pausing freezes the tree")
	_check_state_event(GameManager.GameState.PLAYING, GameManager.GameState.PAUSED, "pause emitted a state change")

	GameManager.resume_game()
	_check(GameManager.state == GameManager.GameState.PLAYING, "resume_game() returns to PLAYING")
	_check(not get_tree().paused, "resuming unfreezes the tree")
	_check_state_event(GameManager.GameState.PAUSED, GameManager.GameState.PLAYING, "resume emitted a state change")

	GameManager.game_over()
	_check(GameManager.state == GameManager.GameState.GAME_OVER, "game_over() enters GAME_OVER")
	_check(get_tree().paused, "game_over() freezes the tree")

	GameManager.start_game()
	_check(GameManager.state == GameManager.GameState.PLAYING, "start_game() enters PLAYING")
	_check(not get_tree().paused, "start_game() unfreezes the tree")

	_check(EventBus.has_signal("relay_activated"), "EventBus has relay_activated")
	_check(EventBus.has_signal("puzzle_completed"), "EventBus has puzzle_completed")
	_check(EventBus.has_signal("signal_coverage_changed"), "EventBus has signal_coverage_changed")
	_check(GameManager.is_playing(), "is_playing() reflects the state")

	_finish()


func _on_state_changed(previous_state: int, current_state: int) -> void:
	_events.append([previous_state, current_state])


func _check_state_event(previous_state: int, current_state: int, label: String) -> void:
	_check(_events.has([previous_state, current_state]), label)


func _check(condition: bool, label: String) -> void:
	print("  ", "ok   " if condition else "FAIL ", label)
	if not condition:
		_failures.append(label)


func _finish() -> void:
	if _failures.is_empty():
		print("CORE TEST PASSED")
		get_tree().quit(0)
	else:
		for failure in _failures:
			printerr("CORE TEST FAILED: ", failure)
		get_tree().quit(1)
