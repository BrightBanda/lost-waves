## First-person view: mouse look, pitch clamp, sprint FOV, crouch eye height and
## head bob. Put this on a head node under a CharacterBody3D. Yaw rotates the
## body so movement follows the view; pitch rotates this node only.
class_name FirstPersonCamera
extends Node3D

@export_group("Mouse Look")
## Degrees of rotation per pixel of mouse movement.
@export_range(0.001, 2.0, 0.001) var mouse_sensitivity: float = 0.12
@export var invert_look_y: bool = false
## Lowest pitch in degrees. -90 looks straight down.
@export_range(-89.0, 0.0, 1.0) var min_pitch_degrees: float = -85.0
## Highest pitch in degrees. 90 looks straight up.
@export_range(0.0, 89.0, 1.0) var max_pitch_degrees: float = 85.0

@export_group("Field of View")
@export_range(30.0, 120.0, 1.0) var default_fov: float = 75.0
@export_range(30.0, 120.0, 1.0) var sprint_fov: float = 82.0
@export var fov_blend_speed: float = 8.0

@export_group("Eye Height")
@export var stand_eye_height: float = 1.62
@export var crouch_eye_height: float = 0.92
@export var eye_height_speed: float = 12.0

@export_group("Head Bob")
@export var head_bob_enabled: bool = true
## Vertical travel in metres at full speed.
@export var bob_vertical_amount: float = 0.035
## Horizontal sway in metres at full speed.
@export var bob_horizontal_amount: float = 0.02
## Full up-and-down cycles per second at bob_reference_speed.
@export var bob_frequency: float = 1.6
## Horizontal speed that produces the full bob amplitude.
@export var bob_reference_speed: float = 6.0
@export var bob_blend_speed: float = 8.0

@export_group("Mouse Capture")
@export var capture_mouse_on_ready: bool = true

var body: CharacterBody3D

@onready var camera: Camera3D = $Camera3D

var _pitch: float = 0.0
var _eye_height: float = 0.0
var _bob_phase: float = 0.0
var _bob_weight: float = 0.0
var _crouched: bool = false
var _sprinting: bool = false


func _ready() -> void:
	body = get_parent() as CharacterBody3D
	if body == null:
		push_error("FirstPersonCamera must be a child of a CharacterBody3D.")

	_eye_height = stand_eye_height
	position = Vector3(0.0, _eye_height, 0.0)
	camera.fov = default_fov
	if capture_mouse_on_ready:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _process(delta: float) -> void:
	_update_eye_height(delta)
	_update_fov(delta)
	_update_head_bob(delta)


func _unhandled_input(event: InputEvent) -> void:
	# Pausing and releasing the mouse are owned by GameManager; this component
	# only re-captures the mouse when the player clicks back into the view.
	if event is InputEventMouseButton and event.pressed:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		return

	# Do not spin the view while the cursor is free for menus.
	if Input.mouse_mode == Input.MOUSE_MODE_VISIBLE:
		return

	if event is InputEventMouseMotion:
		look((event as InputEventMouseMotion).relative)


## Applies a relative mouse movement in pixels. Public so touch, controller and
## tests can rotate the view without synthesising mouse events.
func look(relative: Vector2) -> void:
	if body == null:
		return

	var sensitivity := deg_to_rad(mouse_sensitivity)
	# Yaw around the body's own up axis. On flat levels this is world Y; on a
	# planet it follows the local surface.
	body.rotate_object_local(Vector3.UP, -relative.x * sensitivity)

	var pitch_delta: float = relative.y * sensitivity
	if invert_look_y:
		pitch_delta = -pitch_delta
	_pitch = clampf(
		_pitch - pitch_delta,
		deg_to_rad(min_pitch_degrees),
		deg_to_rad(max_pitch_degrees)
	)
	rotation.x = _pitch


## Sets the camera sensitivity in degrees per pixel.
func set_mouse_sensitivity(degrees_per_pixel: float) -> void:
	mouse_sensitivity = clampf(degrees_per_pixel, 0.001, 2.0)


func set_crouched(value: bool) -> void:
	_crouched = value


func set_sprinting(value: bool) -> void:
	_sprinting = value


## Resets pitch, eye height and head bob, e.g. after a respawn.
func reset_view() -> void:
	_pitch = 0.0
	rotation.x = 0.0
	_bob_phase = 0.0
	_bob_weight = 0.0
	_eye_height = crouch_eye_height if _crouched else stand_eye_height
	position = Vector3(0.0, _eye_height, 0.0)


func get_pitch_degrees() -> float:
	return rad_to_deg(_pitch)


func _update_eye_height(delta: float) -> void:
	var target := crouch_eye_height if _crouched else stand_eye_height
	_eye_height = lerpf(_eye_height, target, _smooth(eye_height_speed, delta))


func _update_fov(delta: float) -> void:
	var target_fov := sprint_fov if _sprinting else default_fov
	camera.fov = lerpf(camera.fov, target_fov, _smooth(fov_blend_speed, delta))


func _update_head_bob(delta: float) -> void:
	if body == null:
		position = Vector3(0.0, _eye_height, 0.0)
		return

	var horizontal_speed := _tangent_speed()
	var speed_ratio := clampf(horizontal_speed / maxf(bob_reference_speed, 0.01), 0.0, 1.5)
	var can_bob := head_bob_enabled and body.is_on_floor() and not _crouched
	var target_weight := speed_ratio if can_bob else 0.0
	_bob_weight = lerpf(_bob_weight, target_weight, _smooth(bob_blend_speed, delta))
	_bob_phase += delta * TAU * bob_frequency * speed_ratio

	var vertical := sin(_bob_phase * 2.0) * bob_vertical_amount * _bob_weight
	var horizontal := sin(_bob_phase) * bob_horizontal_amount * _bob_weight
	position = Vector3(horizontal, _eye_height + vertical, 0.0)


## Smoothing weight for `lerp` that is frame-rate independent and can never
## pass 1.0.
func _smooth(rate: float, delta: float) -> float:
	return 1.0 - exp(-rate * delta)


## Speed along the body's tangent plane. On flat levels the body up is world Y,
## so this matches the old horizontal x/z speed.
func _tangent_speed() -> float:
	var up := body.global_transform.basis.y.normalized()
	var tangent := body.velocity - up * body.velocity.dot(up)
	return tangent.length()
