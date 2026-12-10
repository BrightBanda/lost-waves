## Headless Phase 1 test for the spherical planet: welded cube-sphere geometry,
## deterministic seed output, continuous normals and working collision.
##   godot --headless --path . res://tools/planet_test.tscn
## Exits non-zero on any failed check.
extends Node

const CONFIG_PATH := "res://src/data/planet/default_planet.tres"
const BODY_SCENE := "res://src/world/planet/planet_body.tscn"
const WORLD_SCENE := "res://src/levels/planet_world.tscn"
const SETTLE_FRAMES := 90

var _failures: Array[String] = []


func _ready() -> void:
	print("=== PLANET PHASE 1 TESTS ===")
	var config := load(CONFIG_PATH) as PlanetConfig
	_check(config != null, "default planet config loads")
	if config == null:
		_finish()
		return

	_test_geometry(config)
	_test_determinism(config)
	_test_seed_sensitivity(config)
	_test_displacement_continuity(config)
	await _test_collision()
	await _test_player_on_surface()

	_finish()


func _test_geometry(config: PlanetConfig) -> void:
	var result := PlanetMeshBuilder.build(config)
	var vertices: PackedVector3Array = result["vertices"]
	var normals: PackedVector3Array = result["normals"]
	var indices: PackedInt32Array = result["indices"]
	var collision_faces: PackedVector3Array = result["collision_faces"]

	_check(vertices.size() > 0, "mesh has vertices")
	_check(indices.size() > 0, "mesh has indices")
	_check(indices.size() % 3 == 0, "index count is a multiple of three")
	_check(
		indices.size() / 3 == collision_faces.size() / 3,
		"collision has one face per visual triangle"
	)

	# All six cube faces must contribute geometry.
	var axes := [
		Vector3.RIGHT, Vector3.LEFT, Vector3.UP,
		Vector3.DOWN, Vector3.BACK, Vector3.FORWARD,
	]
	for axis in axes:
		var found := false
		for vertex in vertices:
			if vertex.normalized().dot(axis) > 0.999:
				found = true
				break
		_check(found, "face present toward %s" % axis)

	# Welding means shared edge/corner vertices are stored once, not per face.
	var unshared_limit := 6 * (config.resolution + 1) * (config.resolution + 1)
	_check(vertices.size() < unshared_limit, "shared face edges are welded")

	# Closed manifold: every edge belongs to exactly two triangles.
	var edges := {}
	for k in range(0, indices.size(), 3):
		for edge in 3:
			var a := indices[k + edge]
			var b := indices[k + (edge + 1) % 3]
			var key := Vector2i(mini(a, b), maxi(a, b))
			edges[key] = edges.get(key, 0) + 1
	var open_edges := 0
	for count in edges.values():
		if count != 2:
			open_edges += 1
	_check(open_edges == 0, "mesh is watertight (no open edges)")

	var min_radius := INF
	var max_radius := -INF
	var normals_unit := true
	var normals_outward := true
	for i in vertices.size():
		var radius := vertices[i].length()
		min_radius = minf(min_radius, radius)
		max_radius = maxf(max_radius, radius)
		if absf(normals[i].length() - 1.0) > 0.001:
			normals_unit = false
		if normals[i].dot(vertices[i].normalized()) <= 0.0:
			normals_outward = false

	_check(normals_unit, "all normals are unit length")
	_check(normals_outward, "all normals point away from the centre")
	_check(
		min_radius >= config.planet_radius - config.terrain_amplitude - 0.01
			and max_radius <= config.planet_radius + config.terrain_amplitude + 0.01,
		"vertices stay inside the configured radius band"
	)


func _test_determinism(config: PlanetConfig) -> void:
	var first := PlanetMeshBuilder.build_at_resolution(config, 16)
	var second := PlanetMeshBuilder.build_at_resolution(config, 16)
	_check(first["vertices"] == second["vertices"], "same seed reproduces identical vertices")
	_check(first["normals"] == second["normals"], "same seed reproduces identical normals")
	_check(first["indices"] == second["indices"], "same seed reproduces identical indices")
	_check(
		first["fingerprint"] == second["fingerprint"],
		"same parameters produce the same fingerprint"
	)


func _test_seed_sensitivity(config: PlanetConfig) -> void:
	var other := config.duplicate() as PlanetConfig
	other.world_seed = config.world_seed + 1
	var base := PlanetMeshBuilder.build_at_resolution(config, 16)
	var changed := PlanetMeshBuilder.build_at_resolution(other, 16)
	_check(base["vertices"] != changed["vertices"], "a different seed changes the terrain")
	_check(config.fingerprint() != other.fingerprint(), "fingerprint tracks the seed")


func _test_displacement_continuity(config: PlanetConfig) -> void:
	var noise := PlanetTerrainNoise.new(config)
	var result := PlanetMeshBuilder.build_at_resolution(config, 16)
	var vertices: PackedVector3Array = result["vertices"]
	var worst := 0.0
	for vertex in vertices:
		var expected: float = config.planet_radius + noise.height_at(vertex.normalized())
		worst = maxf(worst, absf(vertex.length() - expected))
	_check(worst < 0.001, "displacement depends only on direction (%.6f m max error)" % worst)


func _test_collision() -> void:
	var body := (load(BODY_SCENE) as PackedScene).instantiate() as PlanetBody
	_check(body != null, "planet body scene instantiates")
	if body == null:
		return

	body.config = load(CONFIG_PATH) as PlanetConfig
	add_child(body)
	await get_tree().physics_frame

	var manager := body.chunk_manager
	_check(manager != null, "planet body owns a chunk manager")
	if manager != null:
		_check(manager.get_loaded_count() > 0, "planet body streams initial chunks")
		_check(manager.get_collision_count() > 0, "nearby chunks build collision")
		var collision_faces := 0
		for chunk in manager.get_loaded_chunks():
			collision_faces += chunk.get_collision_face_count()
		_check(collision_faces > 0, "chunk collision shapes have faces")
		_check(collision_faces % 3 == 0, "chunk collision faces are triangles")

	body.queue_free()
	await get_tree().physics_frame


func _test_player_on_surface() -> void:
	var world := (load(WORLD_SCENE) as PackedScene).instantiate() as Node3D
	_check(world != null, "planet world scene instantiates")
	if world == null:
		return

	add_child(world)
	var player := world.get_node_or_null("Player") as Player
	var planet := world.get_node_or_null("Planet") as PlanetBody
	_check(player != null, "planet world contains the player")
	_check(planet != null, "planet world contains the planet")
	if player == null or planet == null:
		world.queue_free()
		return

	for _i in SETTLE_FRAMES:
		await get_tree().physics_frame

	var expected := planet.get_surface_radius(Vector3.UP)
	var actual := player.global_position.length()
	_check(player.is_on_floor(), "player settles on the planet surface")
	_check(absf(actual - expected) < 2.0, "player rests near the surface (%.2f vs %.2f m)" % [actual, expected])

	world.queue_free()
	await get_tree().physics_frame


func _check(condition: bool, label: String) -> void:
	print("  ", "ok   " if condition else "FAIL ", label)
	if not condition:
		_failures.append(label)


func _finish() -> void:
	if _failures.is_empty():
		print("PLANET PHASE 1 TESTS PASSED")
		get_tree().quit(0)
	else:
		for failure in _failures:
			printerr("PLANET TEST FAILED: ", failure)
		get_tree().quit(1)
