## High-level game/session state: menu, playing, paused, game over and ending.
## Coordinates transitions only; it does not own inventory, suit, health or
## radio-network rules.
##
## Autoload name: GameManager. Pause owns the whole tree and the mouse mode so
## individual components do not have to. See docs/CORE.md.
extends Node

enum GameState { MENU, PLAYING, PAUSED, GAME_OVER, ENDING }

## Current high-level state. The project has no menu scene yet, so the game
## starts in PLAYING.
var state: GameState = GameState.PLAYING
## The state we came from, so a future pause menu can return to it.
var previous_state: GameState = GameState.PLAYING


func _ready() -> void:
	# Keep responding to the pause action while the rest of the tree is frozen.
	process_mode = Node.PROCESS_MODE_ALWAYS


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed("pause"):
		return

	if state == GameState.PLAYING:
		pause_game()
		get_viewport().set_input_as_handled()
	elif state == GameState.PAUSED:
		resume_game()
		get_viewport().set_input_as_handled()


## Changes state and announces it on the EventBus.
func set_state(new_state: GameState) -> void:
	if new_state == state:
		return
	previous_state = state
	state = new_state
	EventBus.game_state_changed.emit(previous_state, state)


## Enters the playing state, unpauses the tree and captures the mouse.
func start_game() -> void:
	get_tree().paused = false
	set_state(GameState.PLAYING)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


## Pauses the tree and releases the mouse, if the game is currently playing.
func pause_game() -> void:
	if state != GameState.PLAYING:
		return
	set_state(GameState.PAUSED)
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


## Unpauses the tree and captures the mouse, if the game is currently paused.
func resume_game() -> void:
	if state != GameState.PAUSED:
		return
	get_tree().paused = false
	set_state(GameState.PLAYING)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


## Enters the game-over state, freezes the session and releases the mouse so
## the death screen can be used. `start_game()` is the respawn/resume path.
func game_over() -> void:
	set_state(GameState.GAME_OVER)
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


## Enters the ending state after the final distress transmission.
func play_ending() -> void:
	set_state(GameState.ENDING)


func is_playing() -> bool:
	return state == GameState.PLAYING


func is_paused() -> bool:
	return state == GameState.PAUSED
