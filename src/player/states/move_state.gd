extends PlayerState

## Walking, sprinting or crouch-walking on the ground.
func physics_update(delta: float) -> void:
	if player.consume_jump():
		state_machine.transition_to("Jump")
		return

	var input_dir := player.get_movement_input()
	if input_dir == Vector2.ZERO:
		state_machine.transition_to("Idle")
		return

	var direction := player.get_wish_direction()
	player.accelerate_horizontal(
		delta,
		direction,
		player.get_target_speed(),
		player.data.ground_acceleration
	)
	player.apply_ground_gravity(delta)
	player.move_and_slide()

	if not player.is_on_floor():
		state_machine.transition_to("Fall")
