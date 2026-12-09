extends PlayerState

## Standing still on the ground. Handles stopping and the transition to move,
## jump, or fall.
func physics_update(delta: float) -> void:
	if player.consume_jump():
		state_machine.transition_to("Jump")
		return

	if player.get_movement_input() != Vector2.ZERO:
		state_machine.transition_to("Move")
		return

	player.decelerate_horizontal(delta, player.data.ground_deceleration)
	player.apply_ground_gravity(delta)
	player.move_and_slide()

	if not player.is_on_floor():
		state_machine.transition_to("Fall")
