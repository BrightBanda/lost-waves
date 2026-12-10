## Headless Phase 2 test for planetary movement: radial gravity, surface
## alignment, jumping and a full circumnavigation across cube faces.
##   godot --headless --path . res://tools/planet_movement_test.tscn
## Exits non-zero on any failed check.
extends Node

const PLAYER_SCENE := "res://src/player/player.tscn"
const BODY_SCENE := "res://src/world/planet/planet_body.tscn"
const MOVEMENT_DATA := "res://src/core/resources/movement/default_movement.tres"

const PLANET_RADIUS := 15.0
const TERRAIN_AMPLITUDE := 0.2
const TEST_WALK_SPEED := 10.0
const SETTLE_FRAMES := 40
const MAX_FRAMES := 1400
const STALL_LIMIT := 120

var _config: PlanetConfig
var _planet: PlanetBody
var _player: Player
var _failures: Array[String] = []


func _ready() -> void:
	print("=== PLANET PHASE 2 TESTS ===")
	_build_world()
	await _wait(SETTLE_FRAMES)
	_test_initial_state()
	await _test_circumnavigation()
	await _test_jump()
	_finish()


func _build_world() -> void:
	_config = PlanetConfig.new()
	_config.planet_radius = PLANET_RADIUS
	_config.resolution = 32
	_config.terrain_amplitude = TERRAIN_AMPLITUDE
	_config.continental_frequency = 1.5
	_config.continental_octaves = 2
	_config.mountain_frequency = 3.0
	_config.mountain_octaves = 2
	_config.detail_frequency = 6.0
	_config.detail_octaves = 1
	_config.world_seed = 7

	_planet = (load(BODY_SCENE) as PackedScene).instantiate() as PlanetBody
	_planet.config = _config
	add_child(_planet)

	var data := (load(MOVEMENT_DATA) as MovementData).duplicate() as MovementData
	data.walk_speed = TEST_WALK_SPEED
	data.sprint_speed = TEST_WALK_SPEED
	data.ground_acceleration = 200.0
	data.ground_deceleration = 200.0

	_player = (load(PLAYER_SCENE) as PackedScene).instantiate() as Player
	_player.data = data
	add_child(_player)

	var up := Vector3.UP
	_player.planet = _planet
	_player.global_position = _planet.get_surface_point(up) + up * 0.1
	_player.global_rotation = Vector3.ZERO
	_player.velocity = Vector3.ZERO
	_player.snap_to_surface()
	_player.set_spawn_transform(_player.global_transform)


func _test_initial_state() -> void:
	var radial := _radial()
	_check(_player.is_on_floor(), "player settles on the planet")
	_check(_player.up.dot(radial) > 0.999, "surface up matches the radial direction")
	_check(_player.up_direction.dot(radial) > 0.999, "up_direction is the radial up")
	_check(
		_player.global_transform.basis.y.normalized().dot(radial) > 0.99,
		"body is aligned to the surface"
	)
	_check(
		absf(_player.global_transform.basis.z.dot(radial)) < 0.05,
		"body forward is tangent to the surface"
	)
	_check(
		absf(_radial_distance() - _planet.get_surface_radius(radial)) < 0.5,
		"player rests on the displaced surface"
	)


func _test_circumnavigation() -> void:
	var circumference := TAU * PLANET_RADIUS
	var start := _player.global_position
	var last := start
	var travelled := 0.0
	var max_radial_error := 0.0
	var max_up_error := 0.0
	var max_step := 0.0
	var grounded := 0
	var frames := 0
	var stall := 0
	var stalled := false
	var faces := {}

	Input.action_press("move_forward")
	while travelled < circumference * 1.02:
		await get_tree().physics_frame
		frames += 1
		var position := _player.global_position
		var step := position.distance_to(last)
		travelled += step
		max_step = maxf(max_step, step)
		last = position

		if step < 0.0005:
			stall += 1
		else:
			stall = 0
		if stall >= STALL_LIMIT:
			stalled = true
			break
		if frames >= MAX_FRAMES:
			break

		if _player.is_on_floor():
			grounded += 1
		var radial := _radial()
		faces[_face_of(radial)] = true
		max_radial_error = maxf(
			max_radial_error,
			absf(_radial_distance() - _planet.get_surface_radius(radial))
		)
		max_up_error = maxf(
			max_up_error,
			_player.global_transform.basis.y.normalized().angle_to(radial)
		)

	Input.action_release("move_forward")
	await _wait(20)

	var returned := _player.global_position.distance_to(start)
	_check(not stalled, "player never gets stuck")
	_check(frames < MAX_FRAMES, "circumnavigation finishes within %d frames" % MAX_FRAMES)
	_check(returned < 8.0, "player returns to the starting area (%.2f m)" % returned)
	_check(
		travelled > circumference * 0.85,
		"player covers at least 85%% of the circumference (%.1f m)" % travelled
	)
	_check(max_radial_error < 1.0, "player stays on the surface (max %.2f m)" % max_radial_error)
	_check(
		max_up_error < deg_to_rad(15.0),
		"body follows the surface (max %.1f deg)" % rad_to_deg(max_up_error)
	)
	_check(max_step < 0.6, "no position discontinuities (max %.2f m/frame)" % max_step)
	_check(grounded > frames * 0.80, "player stays grounded (%d/%d frames)" % [grounded, frames])
	_check(faces.size() >= 3, "crosses several cube faces (%d)" % faces.size())


func _test_jump() -> void:
	var start_radius := _radial_distance()
	var rising := false
	var peak := start_radius
	var landed := false

	Input.action_press("jump")
	for _i in 10:
		await get_tree().physics_frame
		peak = maxf(peak, _radial_distance())
		if _player.get_vertical_speed() > 0.0:
			rising = true
	Input.action_release("jump")

	for _i in 180:
		await get_tree().physics_frame
		peak = maxf(peak, _radial_distance())
		if _player.get_vertical_speed() > 0.0:
			rising = true
		if rising and _player.is_on_floor():
			landed = true
			break

	_check(rising, "jump launches away from the planet centre")
	_check(peak - start_radius > 0.4, "jump clears %.2f m" % (peak - start_radius))
	_check(landed, "jump lands back on the surface")
	if landed:
		var radial := _radial()
		_check(_player.up.dot(radial) > 0.999, "surface up survives the jump")
		_check(
			_player.global_transform.basis.y.dot(radial) > 0.95,
			"body re-aligns after landing"
		)


func _wait(frames: int) -> void:
	for _i in frames:
		await get_tree().physics_frame


func _radial() -> Vector3:
	var radial := _player.global_position - _planet.global_position
	if radial.length_squared() < 0.000001:
		return Vector3.UP
	return radial.normalized()


func _radial_distance() -> float:
	return (_player.global_position - _planet.global_position).length()


func _face_of(direction: Vector3) -> int:
	var ax := absf(direction.x)
	var ay := absf(direction.y)
	var az := absf(direction.z)
	if ax >= ay and ax >= az:
		return 0 if direction.x >= 0.0 else 1
	if ay >= az:
		return 2 if direction.y >= 0.0 else 3
	return 4 if direction.z >= 0.0 else 5


func _check(condition: bool, label: String) -> void:
	print("  ", "ok   " if condition else "FAIL ", label)
	if not condition:
		_failures.append(label)


func _finish() -> void:
	if _failures.is_empty():
		print("PLANET PHASE 2 TESTS PASSED")
		get_tree().quit(0)
	else:
		for failure in _failures:
			printerr("PLANET MOVEMENT TEST FAILED: ", failure)
		get_tree().quit(1)
