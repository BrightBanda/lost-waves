## Headless Phase 6 test for landmarks, resource deposits and biome-driven decor.
##   godot --headless --path . res://tools/planet_content_test.tscn
## Covers definition validity, deterministic placement, constrained spacing,
## spawn-area content, streamed load/unload stability, gameplay interfaces and
## decompression into the existing ResourceNode/Interactable contracts.
## Exits non-zero on any failure.
extends Node

const CONFIG_PATH := "res://src/data/planet/default_planet.tres"
const BIOMES_PATH := "res://src/data/planet/default_biomes.tres"
const CONTENT_PATH := "res://src/data/planet/content/default_content.tres"
const BODY_SCENE := "res://src/world/planet/planet_body.tscn"

const SETTLE_FRAMES := 6

var _failures: Array[String] = []


func _ready() -> void:
	print("=== PLANET PHASE 6 TESTS ===")
	var config := load(CONFIG_PATH) as PlanetConfig
	var biomes := load(BIOMES_PATH) as PlanetBiomeSet
	var content := load(CONTENT_PATH) as PlanetContentSet
	_check(config != null, "default planet config loads")
	_check(biomes != null, "default biome set loads")
	_check(content != null, "default content set loads")
	if config == null or biomes == null or content == null:
		_finish()
		return

	_test_resources(content)
	await _test_body(config, biomes, content)
	_finish()


func _test_resources(content: PlanetContentSet) -> void:
	_check(content.is_valid(), "content set has valid definitions")
	_check(content.landmarks.size() >= 2, "multiple landmark types are defined")
	_check(content.resources.size() >= 1, "resource deposits are defined")
	_check(content.decor.size() >= 3, "multiple decor types are defined")
	_check(
		content.spawn_landmark != null,
		"a landmark is reserved for the spawn area"
	)
	_check(
		content.spawn_landmark.count == 0,
		"the spawn landmark does not also appear in global placement"
	)

	var ids := {}
	var all_valid := true
	var all_scenes := true
	for definition in content.landmarks:
		if definition == null or not definition.is_valid():
			all_valid = false
			continue
		ids[definition.id] = true
		if definition.scene == null:
			all_scenes = false
	for definition in content.resources:
		if definition == null or not definition.is_valid():
			all_valid = false
			continue
		ids[definition.id] = true
		if definition.scene == null:
			all_scenes = false
	for definition in content.decor:
		if definition == null or not definition.is_valid():
			all_valid = false
			continue
		ids[definition.id] = true
		if definition.scene == null:
			all_scenes = false
	_check(all_valid, "every landmark, resource and decor definition is valid")
	_check(all_scenes, "every definition has a reusable scene")
	_check(
		ids.size() == content.landmarks.size() + content.resources.size() + content.decor.size(),
		"content definition ids are unique"
	)

	var changed := content.duplicate() as PlanetContentSet
	changed.decor_min_spacing += 0.5
	_check(
		content.fingerprint() != changed.fingerprint(),
		"content tuning is part of the content fingerprint"
	)


func _test_body(
	config: PlanetConfig,
	biomes: PlanetBiomeSet,
	content: PlanetContentSet
) -> void:
	var body := (load(BODY_SCENE) as PackedScene).instantiate() as PlanetBody
	body.config = config
	body.biome_set = biomes
	body.content_set = content
	add_child(body)
	for _i in SETTLE_FRAMES:
		await get_tree().physics_frame

	var manager := body.content_manager
	_check(manager != null, "body exposes a content manager")
	if manager == null:
		body.queue_free()
		return

	var anchors := manager.get_anchors()
	var landmark_count := 0
	var resource_count := 0
	for anchor in anchors:
		if anchor["kind"] == &"landmark":
			landmark_count += 1
		elif anchor["kind"] == &"resource":
			resource_count += 1
	print(
		"  content anchors: %d landmarks, %d resources, %d total" % [
			landmark_count, resource_count, anchors.size()
		]
	)
	_check(anchors.size() >= 40, "content anchors cover the planet")
	_check(landmark_count >= 4, "multiple landmarks are placed")
	_check(resource_count >= 40, "resource deposits are placed")

	var ids := {}
	var constraints_valid := true
	var tags_valid := true
	var surfaces_valid := true
	var biome_ids := {}
	for anchor in anchors:
		var definition = anchor["definition"]
		var biome := anchor["biome"] as PlanetBiome
		if biome == null:
			tags_valid = false
			continue
		biome_ids[biome.id] = true
		if not ids.has(anchor["id"]):
			ids[anchor["id"]] = true
		else:
			constraints_valid = false
		if (
			anchor["elevation"] < definition.elevation_min - 0.0001
			or anchor["elevation"] > definition.elevation_max + 0.0001
			or anchor["slope"] > definition.max_slope_degrees + 0.01
		):
			constraints_valid = false
		var position: Vector3 = anchor["position"]
		var direction: Vector3 = anchor["direction"]
		if (
			absf(position.length() - body.get_surface_radius(direction)) > 0.001
			or not direction.is_normalized()
		):
			surfaces_valid = false
		if not definition.biome_tags.is_empty():
			var matched := false
			for tag in definition.biome_tags:
				if biome.spawn_tags.has(tag):
					matched = true
					break
			if not matched:
				tags_valid = false

	_check(ids.size() == anchors.size(), "anchor ids are unique")
	_check(constraints_valid, "anchors respect elevation, slope and spacing constraints")
	_check(tags_valid, "anchors only appear in matching biomes")
	_check(surfaces_valid, "anchors sit on the displaced surface")
	_check(
		biome_ids.size() >= 3,
		"content is distributed across multiple biomes (%d)" % biome_ids.size()
	)

	var spacing_valid := true
	for i in anchors.size():
		var a: Dictionary = anchors[i]
		var a_definition = a["definition"]
		for j in range(i + 1, anchors.size()):
			var b: Dictionary = anchors[j]
			var b_definition = b["definition"]
			var spacing := maxf(
				a_definition.min_spacing, b_definition.min_spacing
			)
			if spacing <= 0.0:
				continue
			if (
				(a["position"] as Vector3).distance_to(b["position"] as Vector3)
				< spacing - 0.01
			):
				spacing_valid = false
				break
		if not spacing_valid:
			break
	_check(spacing_valid, "landmark and deposit spacing is respected")

	var spawn_anchor: Dictionary = {}
	var spawn_point := body.get_surface_point(Vector3.UP)
	for anchor in anchors:
		if anchor["id"] == &"landmark:spawn_beacon:spawn":
			spawn_anchor = anchor
			break
	_check(not spawn_anchor.is_empty(), "the spawn beacon anchor is generated")
	if not spawn_anchor.is_empty():
		var spawn_distance := (spawn_anchor["position"] as Vector3).distance_to(
			spawn_point
		)
		_check(
			spawn_distance > 20.0 and spawn_distance < 130.0,
			"the start landmark sits near the player spawn (%.1f m)" % spawn_distance
		)

	var initial_resource_ids := _loaded_ids(manager, &"resource")
	var initial_landmark_ids := _loaded_ids(manager, &"landmark")
	var initial_decor_ids := _loaded_ids(manager, &"decor")
	_check(
		manager.get_loaded_content_count(&"landmark") > 0,
		"a landmark is loaded near the viewer"
	)
	_check(
		manager.get_loaded_content_count(&"resource") > 0,
		"resource deposits are loaded near the viewer"
	)
	_check(
		manager.get_decor_chunk_count() > 0,
		"loaded terrain chunks receive decor"
	)
	_check(
		manager.get_loaded_decor_count() > 0,
		"decor nodes are populated around the viewer"
	)

	var decor_defs := {}
	for definition in content.decor:
		decor_defs[definition.id] = definition
	var decor_valid := true
	var decor_types := {}
	for record in manager.get_decor_records():
		var decor_id := StringName(record["id"])
		var biome_id := StringName(record["biome_id"])
		if not decor_defs.has(decor_id):
			decor_valid = false
			continue
		decor_types[decor_id] = true
		var definition = decor_defs[decor_id]
		var biome := biomes.get_biome(biome_id)
		if biome == null:
			decor_valid = false
			continue
		if not definition.biome_tags.is_empty():
			var matched := false
			for tag in definition.biome_tags:
				if biome.spawn_tags.has(tag):
					matched = true
					break
			if not matched:
				decor_valid = false
	_check(decor_valid, "decor follows biome spawn tags")
	_check(
		decor_types.size() >= 2,
		"the spawn area contains more than one decor type (%d)" % decor_types.size()
	)

	var batches := manager.get_decor_batches()
	var near_instances := 0
	var far_batches := 0
	var batches_valid := true
	for batch in batches:
		if batch.multimesh == null or batch.multimesh.instance_count <= 0:
			batches_valid = false
			continue
		var mesh := batch.multimesh.mesh
		if mesh == null or mesh.get_surface_count() <= 0:
			batches_valid = false
			continue
		for surface in mesh.get_surface_count():
			if mesh.surface_get_material(surface) == null:
				batches_valid = false
		if batch.visibility_range_end <= 0.0:
			batches_valid = false
		if batch.visibility_range_begin > 0.0:
			far_batches += 1
		else:
			near_instances += batch.multimesh.instance_count
	_check(batches.size() > 0, "decor is rendered through MultiMesh batches")
	_check(batches_valid, "every decor batch has instances and a visibility range")
	_check(
		near_instances == manager.get_loaded_decor_count(),
		"every decor record has exactly one full-detail instance"
	)
	_check(
		far_batches > 0,
		"distant decor uses sparse far-detail batches (%d)" % far_batches
	)
	_check(
		manager.get_decor_collision_count() > 0,
		"collidable decor contributes batched chunk collisions"
	)

	var decor_clearance := true
	for record in manager.get_decor_records():
		if (
			(record["position"] as Vector3).distance_to(spawn_point)
			< content.spawn_clear_radius - 0.01
		):
			decor_clearance = false
			break
	_check(decor_clearance, "decor leaves the player spawn point clear")

	var loaded_landmarks := manager.get_loaded_content(&"landmark")
	var landmark_ok := false
	if not loaded_landmarks.is_empty():
		var landmark := loaded_landmarks[0] as PlanetLandmark
		if landmark != null:
			var scanned := [false]
			landmark.scanned.connect(func(_landmark): scanned[0] = true)
			landmark_ok = (
				landmark.landmark_id != &""
				and landmark.display_name != ""
				and landmark.beacon_light != null
				and landmark.can_interact(null)
				and landmark.get_interaction_prompt(null).contains("Scan")
			)
			landmark.interact(null)
			landmark_ok = landmark_ok and scanned[0] and landmark.visited
			var prompt_after := landmark.get_interaction_prompt(null)
			landmark_ok = landmark_ok and not prompt_after.is_empty()
	_check(landmark_ok, "loaded landmarks expose the Interactable contract")

	var loaded_resources := manager.get_loaded_content(&"resource")
	var resource_ok := false
	if not loaded_resources.is_empty():
		var resource := loaded_resources[0] as ResourceNode
		if resource != null:
			var label := resource.get_node_or_null("Label3D") as Label3D
			resource_ok = (
				resource.definition != null
				and resource.persistent_id != &""
				and label != null
				and label.text != ""
				and resource.available_quantity > 0
				and resource.get_interaction_prompt(null) != ""
			)
	_check(resource_ok, "loaded deposits expose the ResourceNode contract")

	var anchor_signature := _anchor_signature(anchors)
	var opposite := body.get_surface_point(Vector3.DOWN) + Vector3.DOWN * 0.5
	body.refresh_chunks(opposite, true)
	for _i in SETTLE_FRAMES:
		await get_tree().physics_frame
	var opposite_resource_ids := _loaded_ids(manager, &"resource")
	_check(
		opposite_resource_ids != initial_resource_ids,
		"distant resource deposits unload when the viewer moves"
	)
	_check(
		manager.get_decor_chunk_count() > 0,
		"decor streams in around the new viewer position"
	)

	body.refresh_chunks(spawn_point + Vector3.UP * 0.5, true)
	for _i in SETTLE_FRAMES:
		await get_tree().physics_frame
	var restored_resource_ids := _loaded_ids(manager, &"resource")
	var restored_landmark_ids := _loaded_ids(manager, &"landmark")
	var restored_decor_ids := _loaded_ids(manager, &"decor")
	_check(
		restored_resource_ids == initial_resource_ids
		and restored_landmark_ids == initial_landmark_ids
		and restored_decor_ids == initial_decor_ids,
		"load/unload/reload returns the same content ids"
	)
	_check(
		_anchor_signature(manager.get_anchors()) == anchor_signature,
		"anchor positions stay stable after streaming"
	)

	body.generate()
	for _i in 2:
		await get_tree().physics_frame
	_check(
		_anchor_signature(manager.get_anchors()) == anchor_signature,
		"regenerating the same seed reproduces every anchor"
	)

	var changed_config := config.duplicate() as PlanetConfig
	changed_config.world_seed += 1
	var changed_body := (load(BODY_SCENE) as PackedScene).instantiate() as PlanetBody
	changed_body.config = changed_config
	changed_body.biome_set = biomes
	changed_body.content_set = content
	add_child(changed_body)
	for _i in 2:
		await get_tree().physics_frame
	_check(
		_anchor_signature(changed_body.content_manager.get_anchors())
		!= anchor_signature,
		"a different world seed changes content placement"
	)
	changed_body.queue_free()
	body.queue_free()
	await get_tree().physics_frame


func _loaded_ids(manager: PlanetContentManager, kind: StringName) -> PackedStringArray:
	var ids := PackedStringArray()
	for node in manager.get_loaded_content(kind):
		ids.append(String(node.get_meta("content_id", &"")))
	ids.sort()
	return ids


func _anchor_signature(anchors: Array[Dictionary]) -> String:
	var text := ""
	for anchor in anchors:
		text += "%s:%s:%s|" % [
			anchor["id"],
			anchor["position"],
			anchor["normal"],
		]
	return text


func _check(condition: bool, label: String) -> void:
	print("  ", "ok   " if condition else "FAIL ", label)
	if not condition:
		_failures.append(label)


func _finish() -> void:
	if _failures.is_empty():
		print("PLANET PHASE 6 TESTS PASSED")
		get_tree().quit(0)
	else:
		for failure in _failures:
			printerr("PLANET CONTENT TEST FAILED: ", failure)
		get_tree().quit(1)
