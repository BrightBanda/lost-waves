## Headless Phase 3 test for fixed-resolution chunk streaming.
##   godot --headless --path . res://tools/planet_chunk_test.tscn
## Covers chunk geometry, matching seam vertices/normals, load/unload cycles,
## selective collision and player support on streamed terrain.
## Exits non-zero on any failed check.
extends Node

const PLAYER_SCENE := "res://src/player/player.tscn"
const BODY_SCENE := "res://src/world/planet/planet_body.tscn"
const MOVEMENT_DATA := "res://src/core/resources/movement/default_movement.tres"

const PLANET_RADIUS := 30.0
const CHUNKS_PER_FACE := 3
const CHUNK_RESOLUTION := 4
const SETTLE_FRAMES := 40

var _config: PlanetConfig
var _failures: Array[String] = []


func _ready() -> void:
	print("=== PLANET PHASE 3 TESTS ===")
	_config = PlanetConfig.new()
	_config.world_seed = 42
	_config.planet_radius = PLANET_RADIUS
	_config.resolution = CHUNKS_PER_FACE * CHUNK_RESOLUTION
	_config.chunks_per_face = CHUNKS_PER_FACE
	_config.chunk_resolution = CHUNK_RESOLUTION
	_config.terrain_amplitude = 1.0
	_config.continental_frequency = 1.5
	_config.continental_octaves = 2
	_config.mountain_frequency = 3.0
	_config.mountain_octaves = 2
	_config.detail_frequency = 6.0
	_config.detail_octaves = 1

	_test_chunk_geometry()
	_test_seams()
	await _test_streaming()
	await _test_chunked_player()
	_finish()


func _test_chunk_geometry() -> void:
	var res := _config.chunk_resolution
	var row := res + 1
	var expected_vertices := row * row
	var expected_triangles := res * res * 6
	var count := 0
	var all_valid := true

	for coord in _all_coords():
		var data := PlanetMeshBuilder.build_chunk(_config, coord)
		count += 1
		if (data["vertices"] as PackedVector3Array).size() != expected_vertices:
			all_valid = false
		if (data["indices"] as PackedInt32Array).size() != expected_triangles:
			all_valid = false
		if (data["collision_faces"] as PackedVector3Array).size() != expected_triangles:
			all_valid = false

		var origin: Vector3 = data["origin"]
		var vertices: PackedVector3Array = data["vertices"]
		var normals: PackedVector3Array = data["normals"]
		var indices: PackedInt32Array = data["indices"]
		if indices.size() % 3 != 0:
			all_valid = false
		for i in vertices.size():
			var world := origin + vertices[i]
			var expected := PlanetMeshBuilder.surface_point(
				_config, world.normalized()
			)
			if world.distance_to(expected) > 0.001:
				all_valid = false
			if absf(normals[i].length() - 1.0) > 0.001:
				all_valid = false
			if normals[i].dot(world.normalized()) <= 0.0:
				all_valid = false

	_check(
		count == 6 * CHUNKS_PER_FACE * CHUNKS_PER_FACE,
		"all six faces produce %d chunks" % count
	)
	_check(all_valid, "chunks have valid local meshes and outward normals")
	_check(
		_config.fingerprint() != _with_chunk_setting(_config).fingerprint(),
		"chunk layout is part of the generation fingerprint"
	)


func _test_seams() -> void:
	var full := PlanetMeshBuilder.build_at_resolution(
		_config, _config.chunked_face_resolution()
	)
	var full_vertices: PackedVector3Array = full["vertices"]
	var expected := {}
	for i in full_vertices.size():
		expected[_direction_key(full_vertices[i].normalized())] = full_vertices[i]

	var chunk_positions := {}
	var chunk_normals := {}
	var missing := 0
	var worst_position := 0.0
	var worst_normal := 0.0

	for coord in _all_coords():
		var data := PlanetMeshBuilder.build_chunk(_config, coord)
		var origin: Vector3 = data["origin"]
		var vertices: PackedVector3Array = data["vertices"]
		var normals: PackedVector3Array = data["normals"]
		for i in vertices.size():
			var world := origin + vertices[i]
			var key := _direction_key(world.normalized())
			if not expected.has(key):
				missing += 1
				continue
			worst_position = maxf(
				worst_position, world.distance_to(expected[key])
			)
			if chunk_positions.has(key):
				worst_position = maxf(
					worst_position,
					world.distance_to(chunk_positions[key])
				)
			else:
				chunk_positions[key] = world

			var normal := normals[i]
			if chunk_normals.has(key):
				worst_normal = maxf(
					worst_normal,
					rad_to_deg(normal.angle_to(chunk_normals[key]))
				)
			else:
				chunk_normals[key] = normal

	_check(missing == 0, "chunk vertices all belong to the full face grid")
	_check(
		chunk_positions.size() == full_vertices.size(),
		"chunks cover every full-grid sample (%d)" % chunk_positions.size()
	)
	_check(
		worst_position < 0.001,
		"shared chunk boundaries match (%.5f m max gap)" % worst_position
	)
	_check(
		worst_normal < 0.01,
		"shared chunk boundaries have matching normals (%.4f deg max)" % worst_normal
	)


func _test_streaming() -> void:
	var body := (load(BODY_SCENE) as PackedScene).instantiate() as PlanetBody
	body.config = _config
	add_child(body)
	await get_tree().physics_frame
	await get_tree().physics_frame

	var manager := body.chunk_manager
	_check(manager != null, "chunk manager exists")
	if manager == null:
		body.queue_free()
		return

	var north := body.to_global(body.get_surface_point(Vector3.UP))
	var south := body.to_global(body.get_surface_point(Vector3.DOWN))
	body.refresh_chunks(north, true)

	var first_coords := manager.get_loaded_coords()
	var first_loaded := manager.get_loaded_count()
	var first_collisions := manager.get_collision_count()
	_check(first_loaded > 0, "nearby chunks load (%d)" % first_loaded)
	_check(first_collisions > 0, "nearby collision chunks build (%d)" % first_collisions)
	_check(
		first_collisions < first_loaded,
		"collision is selective, not every visual chunk"
	)
	_check(
		first_coords.size() == first_loaded,
		"loaded chunk registry has no duplicate coordinates"
	)
	_check(
		manager.get_child_count() == first_loaded,
		"one scene node per loaded chunk"
	)

	var nearest := _nearest_loaded_chunk(manager, body.to_local(north))
	_check(
		nearest != null and nearest.collision_built,
		"the chunk under the viewer has collision"
	)
	var first_chunk_snapshot := {}
	for coord in first_coords:
		var chunk := manager.get_chunk(coord)
		first_chunk_snapshot[coord] = (chunk.result["vertices"] as PackedVector3Array).duplicate()
	_check(
		not manager.update_streaming(north, false),
		"staying in one chunk does not rebuild or reload"
	)

	body.refresh_chunks(south, true)
	var south_coords := manager.get_loaded_coords()
	_check(manager.get_loaded_count() > 0, "distant chunks load after moving")
	_check(manager.get_collision_count() > 0, "collision follows the viewer")
	var old_still_loaded := 0
	for coord in first_coords:
		if south_coords.has(coord):
			old_still_loaded += 1
	_check(
		old_still_loaded < first_loaded,
		"distant chunks unload (%d of %d remain)" % [old_still_loaded, first_loaded]
	)
	_check(
		nearest != null and not south_coords.has(nearest.coord),
		"the viewer's previous chunk unloads"
	)
	_check(
		manager.get_child_count() == manager.get_loaded_count(),
		"unloaded chunk nodes leave the scene tree"
	)

	body.refresh_chunks(north, true)
	var returned_coords := manager.get_loaded_coords()
	_check(
		_dictionary_keys_equal(first_coords, returned_coords),
		"returning to the origin reloads the same chunk set"
	)
	var geometry_stable := true
	for coord in first_coords:
		var chunk := manager.get_chunk(coord)
		if chunk == null:
			geometry_stable = false
			break
		var vertices := chunk.result["vertices"] as PackedVector3Array
		if vertices != first_chunk_snapshot[coord]:
			geometry_stable = false
			break
	_check(geometry_stable, "reloaded chunks regenerate identical geometry")

	# Repeated load/unload must stay stable and duplicate-free.
	var stable := true
	for cycle in 3:
		body.refresh_chunks(south, true)
		if manager.get_loaded_count() <= 0:
			stable = false
		body.refresh_chunks(north, true)
		if manager.get_loaded_coords().size() != manager.get_loaded_count():
			stable = false
		if manager.get_child_count() != manager.get_loaded_count():
			stable = false
	_check(stable, "repeated load/unload cycles stay consistent")

	body.queue_free()
	await get_tree().physics_frame


func _test_chunked_player() -> void:
	var body := (load(BODY_SCENE) as PackedScene).instantiate() as PlanetBody
	body.config = _config
	add_child(body)
	await get_tree().physics_frame

	var player := (load(PLAYER_SCENE) as PackedScene).instantiate() as Player
	var data := (load(MOVEMENT_DATA) as MovementData).duplicate() as MovementData
	player.data = data
	player.collision_layer = 2
	player.collision_mask = 1
	add_child(player)

	var up := Vector3.UP
	player.planet = body
	player.global_position = body.to_global(body.get_surface_point(up) + up * 0.1)
	player.global_rotation = Vector3.ZERO
	player.velocity = Vector3.ZERO
	player.snap_to_surface()
	player.set_spawn_transform(player.global_transform)
	body.refresh_chunks(player.global_position, true)

	for _i in SETTLE_FRAMES:
		await get_tree().physics_frame

	var radial := (player.global_position - body.global_position).normalized()
	var expected := body.get_surface_radius(radial)
	var actual := (player.global_position - body.global_position).length()
	_check(player.is_on_floor(), "player stands on streamed chunk collision")
	_check(
		absf(actual - expected) < 0.5,
		"player rests on the streamed surface (%.2f vs %.2f m)" % [actual, expected]
	)
	_check(
		body.chunk_manager.get_collision_count() > 0,
		"collision remains loaded under the player"
	)

	player.queue_free()
	body.queue_free()
	await get_tree().physics_frame


func _all_coords() -> Array[Vector3i]:
	var result: Array[Vector3i] = []
	for face in 6:
		for chunk_y in CHUNKS_PER_FACE:
			for chunk_x in CHUNKS_PER_FACE:
				result.append(Vector3i(face, chunk_x, chunk_y))
	return result


func _with_chunk_setting(base: PlanetConfig) -> PlanetConfig:
	var other := base.duplicate() as PlanetConfig
	other.chunks_per_face += 1
	return other


func _direction_key(direction: Vector3) -> Vector3i:
	return Vector3i(
		roundi(direction.x * 100000.0),
		roundi(direction.y * 100000.0),
		roundi(direction.z * 100000.0)
	)


func _nearest_loaded_chunk(
	manager: PlanetChunkManager,
	local_position: Vector3
) -> PlanetChunk:
	var nearest: PlanetChunk = null
	var best := INF
	for chunk in manager.get_loaded_chunks():
		var distance := local_position.distance_squared_to(chunk.position)
		if distance < best:
			best = distance
			nearest = chunk
	return nearest


func _dictionary_keys_equal(first: Array[Vector3i], second: Array[Vector3i]) -> bool:
	if first.size() != second.size():
		return false
	for key in first:
		if not second.has(key):
			return false
	return true


func _check(condition: bool, label: String) -> void:
	print("  ", "ok   " if condition else "FAIL ", label)
	if not condition:
		_failures.append(label)


func _finish() -> void:
	if _failures.is_empty():
		print("PLANET PHASE 3 TESTS PASSED")
		get_tree().quit(0)
	else:
		for failure in _failures:
			printerr("PLANET CHUNK TEST FAILED: ", failure)
		get_tree().quit(1)
