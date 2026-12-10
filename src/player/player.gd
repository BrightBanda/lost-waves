class_name Player
extends CharacterBody3D

## First-person walker. The state machine decides movement; this node owns the
## shared state (jump timers, crouching, sprinting) and wires the camera.
##
## Gravity is global -Y by default. When a `PlanetBody` is assigned (directly or
## found in the `planets` group), gravity points at the planet centre, the body
## is aligned to the local surface and movement is solved in the tangent plane.
@export var data: MovementData
## Optional planet. Leave empty for the original flat-level behaviour.
@export var planet: PlanetBody

@onready var state_machine: StateMachine = $StateMachine
@onready var camera: FirstPersonCamera = $Head
@onready var collision: CollisionShape3D = $CollisionShape3D
@onready var ceiling_ray: RayCast3D = $CeilingRay
@onready var interaction: InteractionComponent = $InteractionComponent
@onready var inventory: InventoryComponent = $InventoryComponent
@onready var crafting: CraftingSystem = $CraftingSystem
@onready var health: HealthComponent = $HealthComponent
@onready var suit: SuitComponent = $SuitComponent
@onready var audio: PlayerAudioComponent = $PlayerAudioComponent

## True while the crouch action is held and there is room to stand back up.
var is_crouched: bool = false
## True only while sprinting forward on the ground.
var is_sprinting: bool = false
## Seconds left in which a jump is still allowed after leaving the floor.
var coyote_left: float = 0.0
## Seconds left in which a jump press is remembered before landing.
var jump_buffer_left: float = 0.0

## Unit vector from the planet centre to the body. Always `Vector3.UP` when no
## planet is assigned.
var up: Vector3 = Vector3.UP

var _capsule: CapsuleShape3D
var _spawn_transform: Transform3D


func _ready() -> void:
	_spawn_transform = global_transform

	if health != null and not health.died.is_connected(_on_died):
		health.died.connect(_on_died)

	if data == null:
		push_error("Player needs a MovementData resource.")
		return

	# Duplicate so each player can resize its own capsule.
	_capsule = collision.shape.duplicate() as CapsuleShape3D
	collision.shape = _capsule
	_apply_stance_collision(data.stand_height)

	ceiling_ray.position.y = data.crouch_height
	ceiling_ray.target_position = Vector3.UP * (
		data.stand_height - data.crouch_height + data.stand_headroom_margin
	)


func _physics_process(delta: float) -> void:
	if data == null:
		return

	if planet == null:
		_resolve_planet()
	_update_orientation(delta)
	_update_jump_timers(delta)
	_update_crouch()
	_update_sprint()


## Horizontal input in the range [-1, 1]. Forward is negative Y.
func get_movement_input() -> Vector2:
	return Input.get_vector("move_left", "move_right", "move_forward", "move_backward")


## Input direction in world space, using the body's yaw as forward.
func get_wish_direction() -> Vector3:
	var input_dir := get_movement_input()
	return (transform.basis * Vector3(input_dir.x, 0.0, input_dir.y)).normalized()


func get_target_speed() -> float:
	return data.get_speed(is_crouched, is_sprinting)


## Velocity along the local up axis. Positive means moving away from the
## surface, negative means falling toward it.
func get_vertical_speed() -> float:
	return velocity.dot(up)


## Replaces the vertical component, keeping tangent velocity intact.
func set_vertical_speed(speed: float) -> void:
	velocity += up * (speed - get_vertical_speed())


## Starts a jump away from the surface.
func launch(vertical_speed: float) -> void:
	set_vertical_speed(vertical_speed)


## Scales the rising part of a jump when the jump button is released early.
func cut_jump(multiplier: float) -> void:
	var vertical := get_vertical_speed()
	if vertical > 0.0:
		set_vertical_speed(vertical * multiplier)


## Consumes a buffered jump if one is allowed right now. Returns true when the
## caller should enter the jump state.
func consume_jump() -> bool:
	if jump_buffer_left <= 0.0:
		return false
	if coyote_left <= 0.0 and not is_on_floor():
		return false

	jump_buffer_left = 0.0
	coyote_left = 0.0
	return true


## Accelerates the tangent velocity towards direction * target_speed. The
## vertical component is left untouched.
func accelerate_horizontal(
	delta: float,
	direction: Vector3,
	target_speed: float,
	acceleration: float
) -> void:
	var wish := direction - up * direction.dot(up)
	if wish.length_squared() < 0.000001:
		return
	wish = wish.normalized()

	var tangent := velocity - up * velocity.dot(up)
	var target := wish * target_speed
	var change := target - tangent
	var limit := acceleration * delta
	if change.length() > limit:
		change = change.normalized() * limit
	velocity += change


func decelerate_horizontal(delta: float, deceleration: float) -> void:
	var tangent := velocity - up * velocity.dot(up)
	var speed := tangent.length()
	if speed <= 0.000001:
		return
	var new_speed := maxf(speed - deceleration * delta, 0.0)
	velocity += tangent * (new_speed / speed - 1.0)


## Keeps the body glued to the floor, and applies gravity in the air. On a
## planet the grounded vertical component is pressed slightly into the surface
## so the body follows the curve downhill.
func apply_ground_gravity(delta: float) -> void:
	if is_on_floor():
		var stick: float = data.planet_ground_stick_speed if planet != null else 0.0
		set_vertical_speed(-stick)
	else:
		apply_air_gravity(delta, data.gravity)


## Gravity for the jump and fall states. `gravity` is supplied by the state so
## the rise and descent can have different curves. It always pulls along -up.
func apply_air_gravity(delta: float, gravity: float) -> void:
	var vertical := get_vertical_speed()
	var new_vertical := maxf(vertical - gravity * delta, -data.max_fall_speed)
	set_vertical_speed(new_vertical)


## Air steering towards the input direction, or a gentle slow-down with no
## input. The vertical speed is left alone.
func apply_air_control(delta: float, direction: Vector3) -> void:
	if direction != Vector3.ZERO:
		accelerate_horizontal(delta, direction, data.air_control_speed, data.air_acceleration)
	else:
		decelerate_horizontal(delta, data.air_deceleration)


## Copies the current transform into the respawn point.
func set_spawn_transform(value: Transform3D) -> void:
	_spawn_transform = value


## Immediately aligns the body to the current planet surface. Used on spawn;
## normal movement blends in `_update_orientation`.
func snap_to_surface() -> void:
	if planet == null:
		_resolve_planet()
	if planet == null:
		up = Vector3.UP
		up_direction = Vector3.UP
		return

	_find_up()
	up_direction = up
	global_transform.basis = _basis_for_up(up).orthonormalized()


func _resolve_planet() -> void:
	var node := get_tree().get_first_node_in_group("planets")
	if node is PlanetBody:
		planet = node


func _find_up() -> void:
	var radial := global_position - planet.global_position
	if radial.length_squared() < 0.000001:
		up = Vector3.UP
	else:
		up = radial.normalized()


## Gravity points at the planet centre, so the surface up is radial. Grounded
## bodies align to the floor normal; airborne bodies align to the radial up.
func _update_orientation(delta: float) -> void:
	if planet == null:
		up = Vector3.UP
		up_direction = Vector3.UP
		return

	_find_up()
	up_direction = up

	var target_up := up
	if is_on_floor():
		var floor_normal := get_floor_normal()
		if floor_normal.length_squared() > 0.5:
			floor_normal = floor_normal.normalized()
			if floor_normal.dot(up) > 0.0:
				target_up = floor_normal

	_align_basis(_basis_for_up(target_up), delta)


## Builds a surface-aligned basis that keeps the current heading. The current
## forward is projected onto the plane tangent to `target_up`.
func _basis_for_up(target_up: Vector3) -> Basis:
	var forward := -global_transform.basis.z
	forward = forward - target_up * forward.dot(target_up)
	if forward.length_squared() < 0.000001:
		forward = target_up.cross(Vector3.RIGHT)
		if forward.length_squared() < 0.000001:
			forward = target_up.cross(Vector3.FORWARD)
	forward = forward.normalized()

	var right := forward.cross(target_up).normalized()
	return Basis(right, target_up, -forward)


func _align_basis(target: Basis, delta: float) -> void:
	if data == null:
		global_transform.basis = target.orthonormalized()
		return

	var weight := 1.0 - exp(-data.planet_orientation_speed * delta)
	var current := global_transform.basis.get_rotation_quaternion()
	var wanted := target.get_rotation_quaternion()
	global_transform.basis = Basis(current.slerp(wanted, weight)).orthonormalized()


func _update_jump_timers(delta: float) -> void:
	if is_on_floor():
		coyote_left = data.coyote_time
	else:
		coyote_left = maxf(coyote_left - delta, 0.0)

	if Input.is_action_just_pressed("jump"):
		jump_buffer_left = data.jump_buffer_time
	else:
		jump_buffer_left = maxf(jump_buffer_left - delta, 0.0)


func _update_crouch() -> void:
	var wants_crouch := Input.is_action_pressed("crouch")
	if wants_crouch and not is_crouched:
		_set_crouched(true)
	elif not wants_crouch and is_crouched and _has_headroom():
		_set_crouched(false)


func _has_headroom() -> bool:
	ceiling_ray.force_raycast_update()
	return not ceiling_ray.is_colliding()


func _set_crouched(value: bool) -> void:
	is_crouched = value
	_apply_stance_collision(data.crouch_height if value else data.stand_height)
	camera.set_crouched(value)


func _apply_stance_collision(height: float) -> void:
	_capsule.height = height
	collision.position.y = height * 0.5


func _update_sprint() -> void:
	is_sprinting = (
		not is_crouched
		and Input.is_action_pressed("move_forward")
		and Input.is_action_pressed("sprint")
		and get_movement_input() != Vector2.ZERO
	)
	camera.set_sprinting(is_sprinting)


func _on_died() -> void:
	EventBus.player_died.emit(self)
	GameManager.game_over()


## Returns to the spawn captured on ready, restores health and suit, and clears
## movement state. Inventory is intentionally kept.
func respawn() -> void:
	global_transform = _spawn_transform
	velocity = Vector3.ZERO
	is_crouched = false
	is_sprinting = false
	coyote_left = 0.0
	jump_buffer_left = 0.0

	if data != null:
		_apply_stance_collision(data.stand_height)
	if state_machine != null and state_machine.states.has("idle"):
		state_machine.transition_to("idle")
	if health != null:
		health.reset()
	if suit != null:
		suit.reset()
	if camera != null:
		camera.set_crouched(false)
		camera.set_sprinting(false)
		camera.reset_view()
	if planet != null:
		snap_to_surface()
