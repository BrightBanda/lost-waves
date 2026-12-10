## Headless Phase 4 test for layered natural terrain and the terrain material.
##   godot --headless --path . res://tools/planet_terrain_test.tscn
## Covers layer contribution, determinism, direction-only continuity, the
## reference-mesh radius band, fingerprint sensitivity and shader material setup.
## Exits non-zero on any failed check.
extends Node

const CONFIG_PATH := "res://src/data/planet/default_planet.tres"
const BODY_SCENE := "res://src/world/planet/planet_body.tscn"
const MATERIAL_PATH := "res://src/data/planet/default_terrain_material.tres"

const SAMPLE_COUNT := 2048
const SETTLE_FRAMES := 5

var _failures: Array[String] = []


func _ready() -> void:
	print("=== PLANET PHASE 4 TESTS ===")
	var config := load(CONFIG_PATH) as PlanetConfig
	_check(config != null, "default planet config loads")
	if config == null:
		_finish()
		return

	_test_layers(config)
	_test_determinism(config)
	_test_continuity(config)
	_test_fingerprint(config)
	_test_reference_mesh(config)
	await _test_material(config)

	_finish()


func _test_layers(config: PlanetConfig) -> void:
	var noise := PlanetTerrainNoise.new(config)
	var amplitude := config.terrain_amplitude
	var height_min := INF
	var height_max := -INF
	var continental_min := INF
	var continental_max := -INF
	var mountain_max := -INF
	var detail_min := INF
	var detail_max := -INF
	var mountain_samples := 0
	var sum_error := 0.0
	var band_error := 0.0

	for i in SAMPLE_COUNT:
		var direction := _fibonacci_direction(i, SAMPLE_COUNT)
		var layers := noise.height_components(direction)
		var height := noise.height_at(direction)
		height_min = minf(height_min, height)
		height_max = maxf(height_max, height)
		continental_min = minf(continental_min, layers["continental"])
		continental_max = maxf(continental_max, layers["continental"])
		mountain_max = maxf(mountain_max, layers["mountain"])
		detail_min = minf(detail_min, layers["detail"])
		detail_max = maxf(detail_max, layers["detail"])
		sum_error = maxf(
			sum_error,
			absf(
				height
				- (layers["continental"] + layers["mountain"] + layers["detail"])
			)
		)
		band_error = maxf(band_error, absf(height))
		if layers["mountain"] > 0.001:
			mountain_samples += 1

	_check(
		height_max > amplitude * 0.55,
		"continental uplift reaches high ground (%.2f m)" % height_max
	)
	_check(
		height_min < -amplitude * 0.12,
		"terrain includes valleys and depressions (%.2f m)" % height_min
	)
	_check(
		height_max - height_min > amplitude * 0.9,
		"terrain has strong vertical variation (%.2f m)" % (height_max - height_min)
	)
	_check(
		continental_max > 0.0 and continental_min < 0.0,
		"continental layer produces uplift and depression"
	)
	_check(
		mountain_max > amplitude * 0.04,
		"mountain layer contributes ridged elevation (%.2f m)" % mountain_max
	)
	_check(
		mountain_samples > SAMPLE_COUNT * 0.10,
		"mountains appear across a meaningful area (%d samples)" % mountain_samples
	)
	_check(
		detail_max - detail_min > amplitude * 0.02,
		"detail layer adds small-scale variation (%.2f m)" % (detail_max - detail_min)
	)
	_check(sum_error < 0.0001, "layer components sum to the final height")
	_check(
		band_error <= amplitude + 0.0001,
		"layered height stays inside the configured amplitude band"
	)


func _test_determinism(config: PlanetConfig) -> void:
	var first := PlanetTerrainNoise.new(config)
	var second := PlanetTerrainNoise.new(config)
	var same := true
	for i in 64:
		var direction := _fibonacci_direction(i, 64)
		if absf(first.height_at(direction) - second.height_at(direction)) > 0.0000001:
			same = false
	_check(same, "same seed and layer settings reproduce identical terrain")

	var other := config.duplicate() as PlanetConfig
	other.world_seed += 1
	var changed := PlanetTerrainNoise.new(other)
	var difference := 0.0
	for i in 64:
		var direction := _fibonacci_direction(i, 64)
		difference = maxf(
			difference,
			absf(first.height_at(direction) - changed.height_at(direction))
		)
	_check(difference > 0.001, "a different seed changes the layered terrain")

	var remixed := config.duplicate() as PlanetConfig
	remixed.detail_weight = 0.0
	var remixed_noise := PlanetTerrainNoise.new(remixed)
	difference = 0.0
	for i in 64:
		var direction := _fibonacci_direction(i, 64)
		difference = maxf(
			difference,
			absf(first.height_at(direction) - remixed_noise.height_at(direction))
		)
	_check(difference > 0.0001, "layer weights change the final terrain")


func _test_continuity(config: PlanetConfig) -> void:
	var noise := PlanetTerrainNoise.new(config)
	var scaled := true
	var boundary := true
	for i in 32:
		var t := -1.0 + 2.0 * float(i) / 31.0
		var direction := PlanetMeshBuilder.face_direction(0, 1.0, t)
		if absf(
			noise.height_at(direction) - noise.height_at(direction * 100.0)
		) > 0.0001:
			scaled = false

		# +X edge shares directions with the corresponding +Z and -Z edges.
		var plus_z := PlanetMeshBuilder.face_direction(4, 1.0, t)
		var minus_z := PlanetMeshBuilder.face_direction(5, -1.0, t)
		var plus_x := PlanetMeshBuilder.face_direction(0, -1.0, t)
		var plus_x_top := PlanetMeshBuilder.face_direction(0, t, 1.0)
		var plus_y := PlanetMeshBuilder.face_direction(2, 1.0, t)
		if (
			absf(noise.height_at(plus_z) - noise.height_at(plus_x)) > 0.0000001
			or absf(noise.height_at(minus_z) - noise.height_at(direction)) > 0.0000001
			or absf(noise.height_at(plus_y) - noise.height_at(plus_x_top)) > 0.0000001
		):
			boundary = false

	_check(scaled, "height depends only on the normalized direction")
	_check(boundary, "height is continuous across representative cube-face edges")


func _test_fingerprint(config: PlanetConfig) -> void:
	var changed := config.duplicate() as PlanetConfig
	changed.mountain_weight += 0.1
	_check(
		config.fingerprint() != changed.fingerprint(),
		"layer settings are part of the generation fingerprint"
	)


func _test_reference_mesh(config: PlanetConfig) -> void:
	var result := PlanetMeshBuilder.build_at_resolution(config, 24)
	var vertices: PackedVector3Array = result["vertices"]
	var normals: PackedVector3Array = result["normals"]
	var min_radius := INF
	var max_radius := -INF
	var outward := true
	for i in vertices.size():
		var radius := vertices[i].length()
		min_radius = minf(min_radius, radius)
		max_radius = maxf(max_radius, radius)
		if normals[i].dot(vertices[i].normalized()) <= 0.0:
			outward = false

	_check(
		min_radius >= config.planet_radius - config.terrain_amplitude - 0.01,
		"layered terrain respects the inner radius bound"
	)
	_check(
		max_radius <= config.planet_radius + config.terrain_amplitude + 0.01,
		"layered terrain respects the outer radius bound"
	)
	_check(outward, "layered reference mesh normals still point outward")
	_check(
		max_radius - min_radius > config.terrain_amplitude * 0.5,
		"reference mesh contains visible relief (%.2f m)" % (max_radius - min_radius)
	)


func _test_material(config: PlanetConfig) -> void:
	var palette := load(MATERIAL_PATH) as PlanetTerrainMaterial
	_check(palette != null, "default terrain material loads")
	if palette != null:
		var material := palette.create_material(config, Vector3(10, 20, 30))
		_check(material.shader != null, "terrain material loads its shader")
		_check(
			is_equal_approx(
				material.get_shader_parameter("base_radius"),
				config.planet_radius
			),
			"terrain shader receives the planet radius"
		)
		_check(
			is_equal_approx(
				material.get_shader_parameter("height_range"),
				config.terrain_amplitude
			),
			"terrain shader receives the height range"
		)
		_check(
			material.get_shader_parameter("planet_center") == Vector3(10, 20, 30),
			"terrain shader receives the planet centre"
		)

	var body := (load(BODY_SCENE) as PackedScene).instantiate() as PlanetBody
	body.config = config
	body.terrain_material = palette
	add_child(body)
	for _i in SETTLE_FRAMES:
		await get_tree().physics_frame

	var chunks := body.chunk_manager.get_loaded_chunks()
	_check(chunks.size() > 0, "terrain body streams chunks with the new palette")
	if chunks.size() > 0:
		var mesh_instance := chunks[0].get_node_or_null("MeshInstance3D") as MeshInstance3D
		_check(mesh_instance != null, "chunk has a visual mesh")
		if mesh_instance != null and mesh_instance.mesh != null:
			var material := mesh_instance.mesh.surface_get_material(0)
			_check(
				material is ShaderMaterial,
				"chunks use the terrain shader material"
			)

	body.queue_free()
	await get_tree().physics_frame


func _fibonacci_direction(index: int, count: int) -> Vector3:
	var y := 1.0 - 2.0 * (float(index) + 0.5) / float(count)
	var radius := sqrt(maxf(0.0, 1.0 - y * y))
	var angle := float(index) * PI * (3.0 - sqrt(5.0))
	return Vector3(cos(angle) * radius, y, sin(angle) * radius).normalized()


func _check(condition: bool, label: String) -> void:
	print("  ", "ok   " if condition else "FAIL ", label)
	if not condition:
		_failures.append(label)


func _finish() -> void:
	if _failures.is_empty():
		print("PLANET PHASE 4 TESTS PASSED")
		get_tree().quit(0)
	else:
		for failure in _failures:
			printerr("PLANET TERRAIN TEST FAILED: ", failure)
		get_tree().quit(1)
