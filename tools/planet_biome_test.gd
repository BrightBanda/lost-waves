## Headless Phase 5 test for biome resources and deterministic environmental
## regions.
##   godot --headless --path . res://tools/planet_biome_test.tscn
## Covers biome-resource validity, environmental field ranges, deterministic
## biome distribution, face continuity, per-biome chunk materials, spawn rules,
## fingerprints and unload/reload stability. Exits non-zero on any failure.
extends Node

const CONFIG_PATH := "res://src/data/planet/default_planet.tres"
const BIOMES_PATH := "res://src/data/planet/default_biomes.tres"
const BODY_SCENE := "res://src/world/planet/planet_body.tscn"

const SAMPLE_COUNT := 4096
const SETTLE_FRAMES := 5

var _failures: Array[String] = []


func _ready() -> void:
	print("=== PLANET PHASE 5 TESTS ===")
	var config := load(CONFIG_PATH) as PlanetConfig
	var biomes := load(BIOMES_PATH) as PlanetBiomeSet
	_check(config != null, "default planet config loads")
	_check(biomes != null, "default biome set loads")
	if config == null or biomes == null:
		_finish()
		return

	_test_resources(biomes)
	_test_environment_fields(config, biomes)
	_test_determinism(config, biomes)
	_test_continuity(config, biomes)
	_test_chunk_surfaces(config, biomes)
	_test_fingerprints(config, biomes)
	await _test_body(config, biomes)

	_finish()


func _test_resources(biomes: PlanetBiomeSet) -> void:
	_check(biomes.is_valid(), "biome set has valid unique definitions")
	_check(biomes.biomes.size() >= 5, "at least five biomes are defined")
	_check(
		biomes.get_fallback() != null and biomes.get_fallback().id == &"plains",
		"plains is the fallback biome"
	)

	var ids := {}
	var materials_valid := true
	var ranges_valid := true
	for biome in biomes.biomes:
		if biome == null:
			materials_valid = false
			continue
		ids[biome.id] = true
		if biome.terrain_material == null:
			materials_valid = false
		if not biome.is_valid():
			ranges_valid = false
	_check(ids.size() == biomes.biomes.size(), "biome ids are unique")
	_check(materials_valid, "every biome has a terrain palette")
	_check(ranges_valid, "every biome range is ordered and valid")

	var sorted := biomes.sorted_biomes()
	var priority_order := true
	for i in range(1, sorted.size()):
		if sorted[i - 1].priority < sorted[i].priority:
			priority_order = false
	_check(priority_order, "biomes are selected in descending priority")
	_check(
		sorted[0].id == &"polar" and sorted[sorted.size() - 1].id == &"plains",
		"priority order favours specific biomes before plains"
	)


func _test_environment_fields(
	config: PlanetConfig,
	biomes: PlanetBiomeSet
) -> void:
	var map := PlanetBiomeMap.new(config, biomes)
	var elevation_min := INF
	var elevation_max := -INF
	var temperature_min := INF
	var temperature_max := -INF
	var moisture_min := INF
	var moisture_max := -INF
	var counts := {}
	var all_in_range := true
	var all_selected := true
	var biome_matches := true

	for i in SAMPLE_COUNT:
		var direction := _fibonacci_direction(i, SAMPLE_COUNT)
		var sample := map.sample(direction)
		elevation_min = minf(elevation_min, sample["elevation"])
		elevation_max = maxf(elevation_max, sample["elevation"])
		temperature_min = minf(temperature_min, sample["temperature"])
		temperature_max = maxf(temperature_max, sample["temperature"])
		moisture_min = minf(moisture_min, sample["moisture"])
		moisture_max = maxf(moisture_max, sample["moisture"])
		var biome := sample["biome"] as PlanetBiome
		if biome == null:
			all_selected = false
			continue
		counts[biome.id] = counts.get(biome.id, 0) + 1
		if not biome.contains(
			sample["elevation"], sample["temperature"], sample["moisture"]
		):
			biome_matches = false
		if (
			sample["elevation"] < -1.0
			or sample["elevation"] > 1.0
			or sample["temperature"] < 0.0
			or sample["temperature"] > 1.0
			or sample["moisture"] < 0.0
			or sample["moisture"] > 1.0
		):
			all_in_range = false

	print("  biome sample counts: ", counts)
	_check(all_in_range, "environment fields stay in their normalized ranges")
	_check(all_selected, "every sampled direction receives a biome")
	_check(biome_matches, "selected biomes contain their environment values")
	_check(
		temperature_max - temperature_min > 0.65,
		"temperature spans cold and warm regions"
	)
	_check(
		moisture_max - moisture_min > 0.25,
		"moisture has meaningful regional variation"
	)
	_check(
		elevation_max - elevation_min > 0.5,
		"biome elevation follows the terrain relief"
	)

	var polar_temperature := _average_temperature(map, 0.92)
	var equatorial_temperature := _average_temperature(map, 0.0)
	_check(
		polar_temperature < equatorial_temperature - 0.35,
		"poles are colder than the equator (%.2f vs %.2f)" % [
			polar_temperature, equatorial_temperature
		]
	)

	var biomes_present := counts.size()
	_check(
		biomes_present == biomes.biomes.size(),
		"all %d biomes appear on the planet (%d found)" % [
			biomes.biomes.size(), biomes_present
		]
	)
	for biome in biomes.biomes:
		_check(
			counts.get(biome.id, 0) > 0,
			"biome '%s' is distributed on the planet" % biome.id
		)


func _test_determinism(config: PlanetConfig, biomes: PlanetBiomeSet) -> void:
	var first := PlanetBiomeMap.new(config, biomes)
	var second := PlanetBiomeMap.new(config, biomes)
	var same := true
	for i in 128:
		var direction := _fibonacci_direction(i, 128)
		var a := first.sample(direction)
		var b := second.sample(direction)
		if (
			absf(a["temperature"] - b["temperature"]) > 0.0000001
			or absf(a["moisture"] - b["moisture"]) > 0.0000001
			or a["biome_id"] != b["biome_id"]
		):
			same = false
	_check(same, "same seed and biome resources reproduce the same regions")

	var other := config.duplicate() as PlanetConfig
	other.world_seed += 1
	var changed := PlanetBiomeMap.new(other, biomes)
	var difference := 0.0
	var biome_changed := false
	for i in 128:
		var direction := _fibonacci_direction(i, 128)
		var a := first.sample(direction)
		var b := changed.sample(direction)
		difference = maxf(
			difference,
			maxf(
				absf(a["temperature"] - b["temperature"]),
				absf(a["moisture"] - b["moisture"])
			)
		)
		if a["biome_id"] != b["biome_id"]:
			biome_changed = true
	_check(difference > 0.001, "a different seed changes the environmental fields")
	_check(biome_changed, "a different seed changes biome distribution")


func _test_continuity(config: PlanetConfig, biomes: PlanetBiomeSet) -> void:
	var map := PlanetBiomeMap.new(config, biomes)
	var scaled := true
	var faces_match := true
	for i in 32:
		var t := -1.0 + 2.0 * float(i) / 31.0
		var direction := PlanetMeshBuilder.face_direction(0, 1.0, t)
		var scaled_sample := map.sample(direction * 100.0)
		var direct := map.sample(direction)
		if (
			absf(direct["elevation"] - scaled_sample["elevation"]) > 0.0001
			or absf(direct["temperature"] - scaled_sample["temperature"]) > 0.0001
			or absf(direct["moisture"] - scaled_sample["moisture"]) > 0.0001
			or direct["biome_id"] != scaled_sample["biome_id"]
		):
			scaled = false

		var plus_z := map.sample(PlanetMeshBuilder.face_direction(4, 1.0, t))
		var minus_z := map.sample(PlanetMeshBuilder.face_direction(5, -1.0, t))
		var plus_x := map.sample(PlanetMeshBuilder.face_direction(0, -1.0, t))
		var plus_x_top := map.sample(PlanetMeshBuilder.face_direction(0, t, 1.0))
		var plus_y := map.sample(PlanetMeshBuilder.face_direction(2, 1.0, t))
		if (
			not _samples_match(plus_z, plus_x)
			or not _samples_match(minus_z, direct)
			or not _samples_match(plus_y, plus_x_top)
		):
			faces_match = false

	_check(scaled, "environment depends only on normalized direction")
	_check(faces_match, "environment and biomes are continuous across face edges")


func _test_chunk_surfaces(config: PlanetConfig, biomes: PlanetBiomeSet) -> void:
	var noise := PlanetTerrainNoise.new(config)
	var map := PlanetBiomeMap.new(config, biomes, noise)
	var all_covered := true
	var ids_valid := true
	var deterministic := true
	var multi_surface := 0
	var total_surfaces := 0
	var seen_ids := {}

	for face in 6:
		for chunk_y in config.chunks_per_face:
			for chunk_x in config.chunks_per_face:
				var coord := Vector3i(face, chunk_x, chunk_y)
				var data := PlanetMeshBuilder.build_chunk(
					config, coord, noise, map
				)
				var indices: PackedInt32Array = data["indices"]
				if not data.has("surface_indices"):
					all_covered = false
					continue
				var surfaces: Dictionary = data["surface_indices"]
				var surface_total := 0
				for biome_id in surfaces:
					var surface: PackedInt32Array = surfaces[biome_id]
					surface_total += surface.size()
					seen_ids[biome_id] = true
					if biome_id != &"" and biomes.get_biome(biome_id) == null:
						ids_valid = false
				if surface_total != indices.size():
					all_covered = false
				total_surfaces += surfaces.size()
				if surfaces.size() > 1:
					multi_surface += 1

				var repeat := PlanetMeshBuilder.build_chunk(
					config, coord, noise, map
				)
				if repeat["surface_indices"] != surfaces:
					deterministic = false

	_check(all_covered, "biome surfaces cover every chunk triangle")
	_check(ids_valid, "chunk surfaces only reference known biome ids")
	_check(
		total_surfaces >= 6 * config.chunks_per_face * config.chunks_per_face,
		"every chunk has at least one biome surface"
	)
	_check(
		multi_surface > 0,
		"some chunks contain more than one biome surface (%d)" % multi_surface
	)
	_check(deterministic, "chunk biome surfaces are deterministic")
	_check(
		seen_ids.size() >= biomes.biomes.size(),
		"streamed chunk biomes include all defined regions"
	)


func _test_fingerprints(config: PlanetConfig, biomes: PlanetBiomeSet) -> void:
	var config_changed := config.duplicate() as PlanetConfig
	config_changed.temperature_frequency += 0.1
	_check(
		config.fingerprint() != config_changed.fingerprint(),
		"environment frequencies are part of the config fingerprint"
	)

	var biomes_changed := biomes.duplicate() as PlanetBiomeSet
	var biome_copies: Array[PlanetBiome] = []
	for biome in biomes.biomes:
		biome_copies.append(biome.duplicate() as PlanetBiome)
	biomes_changed.biomes = biome_copies
	biomes_changed.biomes[0].temperature_max -= 0.05
	_check(
		biomes.fingerprint() != biomes_changed.fingerprint(),
		"biome ranges and palettes are part of the biome fingerprint"
	)


func _test_body(config: PlanetConfig, biomes: PlanetBiomeSet) -> void:
	var body := (load(BODY_SCENE) as PackedScene).instantiate() as PlanetBody
	body.config = config
	body.biome_set = biomes
	add_child(body)
	for _i in SETTLE_FRAMES:
		await get_tree().physics_frame

	var up := Vector3.UP
	var sample := body.get_environment_at(up)
	var biome := body.get_biome_at(up)
	_check(not sample.is_empty(), "body samples environmental fields")
	_check(biome != null, "body selects a biome at the north pole")
	_check(
		body.get_biome_material(biome.id) is ShaderMaterial,
		"body creates a shader material for the selected biome"
	)

	var rules := body.get_spawn_rules_at(up)
	_check(
		not rules.is_empty() and rules["biome_id"] == biome.id,
		"body exposes biome spawn rules"
	)

	var chunks := body.chunk_manager.get_loaded_chunks()
	_check(chunks.size() > 0, "biome body streams chunks")
	var materialised := true
	var multi_surface_seen := false
	for chunk in chunks:
		var mesh_instance := chunk.get_node_or_null("MeshInstance3D") as MeshInstance3D
		if mesh_instance == null or mesh_instance.mesh == null:
			materialised = false
			continue
		var mesh := mesh_instance.mesh
		if mesh.get_surface_count() <= 0:
			materialised = false
			continue
		if mesh.get_surface_count() > 1:
			multi_surface_seen = true
		for surface in mesh.get_surface_count():
			if not (mesh.surface_get_material(surface) is ShaderMaterial):
				materialised = false
	_check(materialised, "every chunk surface has a terrain shader material")
	_check(
		multi_surface_seen,
		"at least one streamed chunk blends multiple biome palettes"
	)

	var before := body.get_environment_at(Vector3.RIGHT)
	body.chunk_manager.clear_all()
	body.refresh_chunks(body.get_surface_point(Vector3.UP), true)
	for _i in 2:
		await get_tree().physics_frame
	var after := body.get_environment_at(Vector3.RIGHT)
	_check(
		before["biome_id"] == after["biome_id"]
		and absf(before["temperature"] - after["temperature"]) < 0.0000001
		and absf(before["moisture"] - after["moisture"]) < 0.0000001,
		"environment and biome stay stable after chunk unload/reload"
	)

	var world_fingerprint := body.world_fingerprint()
	_check(world_fingerprint.length() == 32, "world fingerprint combines terrain and biomes")
	_check(
		world_fingerprint != config.fingerprint(),
		"world fingerprint includes the biome set"
	)

	var spawn_rules_valid := true
	for candidate in biomes.biomes:
		var payload := candidate.spawn_rules()
		if (
			payload.get("biome_id", &"") != candidate.id
			or payload.get("tags", PackedStringArray()).is_empty()
			or payload.get("landmark_density", -1.0) < 0.0
			or payload.get("resource_density", -1.0) < 0.0
			or payload.get("decoration_density", -1.0) < 0.0
		):
			spawn_rules_valid = false
	_check(spawn_rules_valid, "every biome defines usable spawn rules")

	body.queue_free()
	await get_tree().physics_frame


func _average_temperature(map: PlanetBiomeMap, absolute_y: float) -> float:
	var total := 0.0
	var count := 64
	for i in count:
		var angle := TAU * float(i) / float(count)
		var radius := sqrt(maxf(0.0, 1.0 - absolute_y * absolute_y))
		var direction := Vector3(
			cos(angle) * radius, absolute_y, sin(angle) * radius
		).normalized()
		total += map.sample(direction)["temperature"]
	return total / float(count)


func _samples_match(first: Dictionary, second: Dictionary) -> bool:
	return (
		absf(first["elevation"] - second["elevation"]) < 0.0000001
		and absf(first["temperature"] - second["temperature"]) < 0.0000001
		and absf(first["moisture"] - second["moisture"]) < 0.0000001
		and first["biome_id"] == second["biome_id"]
	)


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
		print("PLANET PHASE 5 TESTS PASSED")
		get_tree().quit(0)
	else:
		for failure in _failures:
			printerr("PLANET BIOME TEST FAILED: ", failure)
		get_tree().quit(1)
