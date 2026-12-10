## Headless Phase 8 test for world persistence and regeneration stability.
##   godot --headless --path . res://tools/planet_persistence_test.tscn
## Covers save/restore of visited landmarks and harvested deposits, fingerprint
## validation, and regeneration with identical content placement.
## Exits non-zero on any failure.
extends Node

const CONFIG_PATH := "res://src/data/planet/default_planet.tres"
const BIOMES_PATH := "res://src/data/planet/default_biomes.tres"
const CONTENT_PATH := "res://src/data/planet/content/default_content.tres"
const BODY_SCENE := "res://src/world/planet/planet_body.tscn"

const SETTLE_FRAMES := 6

var _failures: Array[String] = []


func _ready() -> void:
	print("=== PLANET PHASE 8 PERSISTENCE TESTS ===")
	var config := load(CONFIG_PATH) as PlanetConfig
	var biomes := load(BIOMES_PATH) as PlanetBiomeSet
	var content := load(CONTENT_PATH) as PlanetContentSet
	_check(config != null, "default planet config loads")
	_check(biomes != null, "default biome set loads")
	_check(content != null, "default content set loads")
	if config == null or biomes == null or content == null:
		_finish()
		return

	await _test_save_restore(config, biomes, content)
	await _test_fingerprint_validation(config, biomes, content)
	await _test_regeneration_stability(config, biomes, content)
	_finish()


func _test_save_restore(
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
	_check(manager != null, "content manager exists")

	# Find a loaded landmark and mark it visited
	var loaded_landmarks := manager.get_loaded_content(&"landmark")
	_check(not loaded_landmarks.is_empty(), "at least one landmark loaded")
	var landmark := loaded_landmarks[0] as PlanetLandmark
	landmark.interact(null)
	_check(landmark.visited, "landmark can be visited")
	_check(landmark.scan_count == 1, "scan count increments")

	# Find a loaded resource and harvest it directly (interact needs inventory)
	var loaded_resources := manager.get_loaded_content(&"resource")
	_check(not loaded_resources.is_empty(), "at least one resource loaded")
	var resource := loaded_resources[0] as ResourceNode
	var initial_qty := resource.available_quantity
	resource.available_quantity = maxi(initial_qty - 1, 0)
	resource._update_label()
	if resource.available_quantity <= 0:
		resource.visible = false
		resource.depleted.emit()
	_check(resource.available_quantity < initial_qty, "resource quantity decreases")

	# Save state
	var saved := body.save_world_state()
	_check(not saved.is_empty(), "save_world_state returns data")
	_check(saved.has("world_fingerprint"), "saved state includes fingerprint")
	_check(saved.has("content"), "saved state includes content")
	_check(saved["content"].has("landmarks"), "saved content has landmarks")
	_check(saved["content"].has("resources"), "saved content has resources")
	_check(
		saved["content"]["landmarks"].has(String(landmark.landmark_id)),
		"saved landmark state includes visited landmark"
	)
	_check(
		saved["content"]["resources"].has(String(resource.persistent_id)),
		"saved resource state includes harvested resource"
	)

	# Save IDs before destroying body
	var landmark_id := landmark.landmark_id
	var resource_id := resource.persistent_id
	var resource_qty := resource.available_quantity
	var resource_respawn := resource._respawn_left

	# Destroy and recreate body
	body.queue_free()
	await get_tree().physics_frame

	var body2 := (load(BODY_SCENE) as PackedScene).instantiate() as PlanetBody
	body2.config = config
	body2.biome_set = biomes
	body2.content_set = content
	add_child(body2)
	for _i in SETTLE_FRAMES:
		await get_tree().physics_frame

	# Load state
	var loaded_ok := body2.load_world_state(saved)
	_check(loaded_ok, "load_world_state returns true")

	# Verify landmark restored
	var restored_landmarks := body2.content_manager.get_loaded_content(&"landmark")
	var restored_landmark: PlanetLandmark = null
	for l in restored_landmarks:
		var lm := l as PlanetLandmark
		if lm.landmark_id == landmark_id:
			restored_landmark = lm
			break
	_check(restored_landmark != null, "visited landmark reloads")
	_check(restored_landmark.visited, "landmark visited state restored")
	_check(restored_landmark.scan_count == 1, "landmark scan count restored")

	# Verify resource restored
	var restored_resources := body2.content_manager.get_loaded_content(&"resource")
	var restored_resource: ResourceNode = null
	for r in restored_resources:
		var rn := r as ResourceNode
		if rn.persistent_id == resource_id:
			restored_resource = rn
			break
	_check(restored_resource != null, "harvested resource reloads")
	_check(
		restored_resource.available_quantity == resource_qty,
		"resource available quantity restored"
	)
	_check(
		restored_resource._respawn_left == resource_respawn,
		"resource respawn timer restored"
	)

	body2.queue_free()
	await get_tree().physics_frame


func _test_fingerprint_validation(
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

	# Valid state should load
	var state := body.save_world_state()
	_check(body.load_world_state(state), "same fingerprint loads")

	# Corrupted fingerprint should reject
	state["world_fingerprint"] = "corrupted"
	_check(not body.load_world_state(state), "mismatched fingerprint rejects")

	body.queue_free()
	await get_tree().physics_frame


func _test_regeneration_stability(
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

	var fp1 := body.world_fingerprint()
	_check(fp1.length() == 32, "world fingerprint is MD5")

	# Regenerate
	body.generate()
	for _i in SETTLE_FRAMES:
		await get_tree().physics_frame

	var fp2 := body.world_fingerprint()
	_check(fp1 == fp2, "regeneration preserves world fingerprint")

	# Content anchors should be identical
	var sig1 := _anchor_signature(body.content_manager.get_anchors())
	body.generate()
	for _i in 2:
		await get_tree().physics_frame
	var sig2 := _anchor_signature(body.content_manager.get_anchors())
	_check(sig1 == sig2, "content anchors stable across regeneration")

	body.queue_free()
	await get_tree().physics_frame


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
		print("PLANET PHASE 8 PERSISTENCE TESTS PASSED")
		get_tree().quit(0)
	else:
		for failure in _failures:
			printerr("PLANET PERSISTENCE TEST FAILED: ", failure)
		get_tree().quit(1)
