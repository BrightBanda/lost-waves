## Base contract for anything the player can interact with: resource nodes,
## relay stations, terminals, puzzle panels, containers and so on.
##
## The interaction component only needs three things from a target: whether it
## can be used right now, a short prompt, and the action itself. No node names
## or per-object type checks live in the player. See docs/INTERACTION.md.
class_name Interactable
extends Node3D

## Emitted whenever an interactor successfully interacts with this node.
## Local signal: it stays on the object, not on the EventBus.
signal interacted(interactor: Node)


## Whether `interactor` may interact right now. Override to reject use while
## busy, unpowered, locked or out of range.
func can_interact(_interactor: Node) -> bool:
	return true


## Short label shown to the player while this node is focused.
func get_interaction_prompt(_interactor: Node) -> String:
	return "Interact"


## Runs the interaction. Override to add behaviour, then call super() so
## listeners still receive `interacted`.
func interact(interactor: Node) -> void:
	interacted.emit(interactor)


## Walks up from a physics collider to the Interactable that owns it. Lets an
## Interactable root hold ordinary StaticBody3D/Area3D children.
static func resolve(node: Node) -> Interactable:
	var current := node
	while current != null:
		if current is Interactable:
			return current
		current = current.get_parent()
	return null
