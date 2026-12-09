## A configurable Interactable used by the test world and the Phase 1 main
## world. It counts interactions and can be locked to exercise the contract.
class_name SimpleInteractable
extends Interactable

## Prompt shown when the object is focused.
@export var prompt: String = "Interact"
## When true, can_interact() rejects the player. Used by tests and puzzles.
@export var locked: bool = false

## Number of successful interactions so far.
var activation_count: int = 0


func can_interact(_interactor: Node) -> bool:
	return not locked


func get_interaction_prompt(_interactor: Node) -> String:
	return prompt


func interact(interactor: Node) -> void:
	activation_count += 1
	super.interact(interactor)
