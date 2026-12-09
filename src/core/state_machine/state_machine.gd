## Node-based state machine shared by any actor. Add State children and point
## initial_state at one of them.
class_name StateMachine
extends Node

@export var initial_state: State
var current_state: State
var states: Dictionary = {}


func _ready() -> void:
	# Wait for the owner to be ready so states can reference its onready nodes.
	await owner.ready

	for child in get_children():
		var state := child as State
		if state:
			states[child.name.to_lower()] = state
			state.state_machine = self
			state.setup(owner)

	if initial_state:
		current_state = initial_state
		current_state.enter()


func _physics_process(delta: float) -> void:
	if current_state:
		current_state.physics_update(delta)


## Call this from inside a state to switch to another.
func transition_to(new_state_name: String) -> void:
	var target_state: State = states.get(new_state_name.to_lower())
	if not target_state or target_state == current_state:
		return

	if current_state:
		current_state.exit()

	current_state = target_state
	current_state.enter()
