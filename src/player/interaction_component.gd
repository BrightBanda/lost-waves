## Player-side interaction: reads a forward ray, finds the focused Interactable
## and runs it. It knows nothing about specific stations, resources or puzzles.
##
## Put this on the player, not on targets. The ray should sit under the head so
## it follows the camera pitch. See docs/INTERACTION.md.
class_name InteractionComponent
extends Node

## Emitted when the focused target changes. `prompt` is empty when nothing is
## focused. UI and HUD listen to this to show/hide the interaction prompt.
signal focus_changed(target: Interactable, prompt: String)
## Emitted after a successful interaction.
signal interacted(target: Interactable)

## Ray used to find targets. Assigned in player.tscn.
@export var ray: RayCast3D
## Input action that triggers an interaction.
@export var interact_action: StringName = &"interact"
## How far the player can reach, in metres.
@export var max_distance: float = 3.0

## The Interactable currently under the crosshair, or null.
var focused: Interactable = null


func _ready() -> void:
	if ray == null:
		push_error("InteractionComponent needs a RayCast3D.")
		return
	ray.enabled = true
	ray.collide_with_areas = true
	ray.collide_with_bodies = true
	ray.target_position = Vector3(0.0, 0.0, -max_distance)


func _physics_process(_delta: float) -> void:
	_update_focus()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(interact_action) and try_interact():
		get_viewport().set_input_as_handled()


## The node the component acts on behalf of: its parent (the player).
func get_interactor() -> Node:
	return get_parent()


## Prompt for the focused target, or an empty string.
func get_prompt() -> String:
	if focused == null:
		return ""
	return focused.get_interaction_prompt(get_interactor())


## Interacts with the focused target if one exists and accepts interaction.
## Returns true when an interaction happened.
func try_interact() -> bool:
	if focused == null or not focused.can_interact(get_interactor()):
		return false
	focused.interact(get_interactor())
	interacted.emit(focused)
	return true


func _update_focus() -> void:
	var target: Interactable = null
	if ray != null:
		ray.force_raycast_update()
		if ray.is_colliding():
			var candidate := Interactable.resolve(ray.get_collider())
			if candidate != null and candidate.can_interact(get_interactor()):
				target = candidate

	if target != focused:
		focused = target
		focus_changed.emit(focused, get_prompt())
