## Tunables for a first-person walker, kept in one resource so movement profiles
## can be swapped without touching the states. Create a .tres from this resource.
class_name MovementData
extends Resource

@export_group("Ground Movement")
@export var walk_speed: float = 4.5
@export var sprint_speed: float = 7.0
@export var crouch_speed: float = 2.2
@export var ground_acceleration: float = 55.0
@export var ground_deceleration: float = 65.0

@export_group("Air Movement")
@export var air_control_speed: float = 4.5
@export var air_acceleration: float = 14.0
@export var air_deceleration: float = 5.0
@export var gravity: float = 18.0
@export var max_fall_speed: float = 40.0

@export_group("Jump")
@export var jump_height: float = 1.15
@export var jump_time_to_peak: float = 0.32
@export var jump_time_to_descent: float = 0.26
## Releasing jump this early keeps this share of the upward speed, for a
## shorter jump. Set to 1.0 for a fixed jump height.
@export_range(0.0, 1.0) var jump_release_multiplier: float = 0.5
## Grace period after walking off a ledge during which jump still works.
@export var coyote_time: float = 0.1
## How long before landing a jump press is remembered.
@export var jump_buffer_time: float = 0.12

@export_group("Stance")
@export var stand_height: float = 1.8
@export var crouch_height: float = 1.0
## Extra distance the headroom ray checks above the standing height.
@export var stand_headroom_margin: float = 0.05

@export_group("Planet")
## How quickly the body re-aligns its up axis to the surface. Higher is
## snappier; unused when the player has no planet.
@export var planet_orientation_speed: float = 18.0
## Downward speed applied while grounded on a planet, so the body keeps contact
## with the curved surface instead of hopping off it.
@export var planet_ground_stick_speed: float = 1.0


## Upward speed for a jump that reaches jump_height in jump_time_to_peak.
func get_jump_velocity() -> float:
	return (2.0 * jump_height) / maxf(jump_time_to_peak, 0.01)


## Gravity while rising, derived so every jump reaches jump_height.
func get_jump_gravity() -> float:
	return (2.0 * jump_height) / pow(maxf(jump_time_to_peak, 0.01), 2.0)


## Heavier gravity on the way down, so jumps do not feel floaty.
func get_fall_gravity() -> float:
	return (2.0 * jump_height) / pow(maxf(jump_time_to_descent, 0.01), 2.0)


## Horizontal speed for the current stance and sprint state.
func get_speed(crouched: bool, sprinting: bool) -> float:
	if crouched:
		return crouch_speed
	return sprint_speed if sprinting else walk_speed
