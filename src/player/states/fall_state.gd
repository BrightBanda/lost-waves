extends PlayerState

## Descending after a jump or walking off a ledge. Landing with a buffered jump
## goes straight back into the jump state.
func physics_update(delta: float) -> void:
	player.apply_air_control(delta, player.get_wish_direction())
	player.apply_air_gravity(delta, player.data.get_fall_gravity())
	player.move_and_slide()

	if not player.is_on_floor():
		return

	if player.consume_jump():
		state_machine.transition_to("Jump")
	elif player.get_movement_input() != Vector2.ZERO:
		state_machine.transition_to("Move")
	else:
		state_machine.transition_to("Idle")
