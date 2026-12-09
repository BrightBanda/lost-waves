class_name Player
extends CharacterBody3D

## First-person walker. The state machine decides movement; this node owns the
## shared state (jump timers, crouching, sprinting) and wires the camera.
@export var data: MovementData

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


## Accelerates the horizontal velocity towards direction * target_speed.
func accelerate_horizontal(
	delta: float,
	direction: Vector3,
	target_speed: float,
	acceleration: float
) -> void:
	velocity.x = move_toward(velocity.x, direction.x * target_speed, acceleration * delta)
	velocity.z = move_toward(velocity.z, direction.z * target_speed, acceleration * delta)


func decelerate_horizontal(delta: float, deceleration: float) -> void:
	velocity.x = move_toward(velocity.x, 0.0, deceleration * delta)
	velocity.z = move_toward(velocity.z, 0.0, deceleration * delta)


## Keeps the body glued to the floor, and applies normal gravity in the air.
func apply_ground_gravity(delta: float) -> void:
	if is_on_floor():
		velocity.y = 0.0
	else:
		apply_air_gravity(delta, data.gravity)


## Gravity for the jump and fall states. `gravity` is supplied by the state so
## the rise and descent can have different curves.
func apply_air_gravity(delta: float, gravity: float) -> void:
	velocity.y = maxf(velocity.y - gravity * delta, -data.max_fall_speed)


## Air steering towards the input direction, or a gentle slow-down with no
## input. The jump speed is left alone.
func apply_air_control(delta: float, direction: Vector3) -> void:
	if direction != Vector3.ZERO:
		accelerate_horizontal(delta, direction, data.air_control_speed, data.air_acceleration)
	else:
		decelerate_horizontal(delta, data.air_deceleration)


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
