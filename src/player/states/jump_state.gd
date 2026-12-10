extends PlayerState

## Rising part of a jump. Gravity is derived from the jump height and time to
## peak, so tuning the jump feels the same at any frame rate.
var jump_gravity: float = 0.0


func enter() -> void:
	jump_gravity = player.data.get_jump_gravity()
	player.launch(player.data.get_jump_velocity())


func physics_update(delta: float) -> void:
	# Releasing early cuts the jump short.
	if Input.is_action_just_released("jump") and player.get_vertical_speed() > 0.0:
		player.cut_jump(player.data.jump_release_multiplier)

	player.apply_air_control(delta, player.get_wish_direction())
	player.apply_air_gravity(delta, jump_gravity)
	player.move_and_slide()

	if player.get_vertical_speed() <= 0.0:
		state_machine.transition_to("Fall")
