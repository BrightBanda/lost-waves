## Streams deterministic landmarks, resource deposits and biome-driven decor
## around the player.
##
## Global anchors are generated once from the world seed and definition
## constraints. Landmarks and deposits load within their configured chord
## radius. Decor is generated per loaded terrain chunk, weighted by biome spawn
## rules, and disappears with that chunk. See docs/PLANET.md.
class_name PlanetContentManager
extends Node3D

const KIND_LANDMARK := &"landmark"
const KIND_RESOURCE := &"resource"

## How often automatic viewer/content updates are attempted, in seconds.
@export var stream_interval: float = 0.25

var _body: PlanetBody
var _config: PlanetConfig
var _noise: PlanetTerrainNoise
var _biome_map: PlanetBiomeMap
var _content_set: PlanetContentSet
var _chunk_manager: PlanetChunkManager

var _anchors: Array[Dictionary] = []
var _loaded: Dictionary = {}  # StringName -> Node3D
var _decor_chunks: Dictionary = {}  # Vector3i -> Node3D
var _viewer: Node3D
var _stream_timer: float = 0.0
var _configured: bool = false


func _physics_process(delta: float) -> void:
	if not _configured:
		return

	_stream_timer -= delta
	if _stream_timer > 0.0:
		return
	_stream_timer = maxf(stream_interval, 0.0)

	if _viewer == null or not is_instance_valid(_viewer):
		_viewer = _find_viewer()
	if _viewer != null:
		update_streaming(_viewer.global_position)


## Configures content generation. Passing a null or invalid set leaves the
## manager idle so planet physics tests do not pay for content.
func configure(
	body: PlanetBody,
	config: PlanetConfig,
	noise: PlanetTerrainNoise,
	biome_map: PlanetBiomeMap,
	content_set: PlanetContentSet,
	chunk_manager: PlanetChunkManager
) -> void:
	clear_content()
	_body = body
	_config = config
	_noise = noise
	_biome_map = biome_map
	_content_set = content_set
	_configured = (
		body != null
		and config != null
		and noise != null
		and biome_map != null
		and content_set != null
		and content_set.is_valid()
	)

	if _chunk_manager != null and _chunk_manager.streaming_updated.is_connected(
		_on_streaming_updated
	):
		_chunk_manager.streaming_updated.disconnect(_on_streaming_updated)
	_chunk_manager = chunk_manager
	if _chunk_manager != null:
		_chunk_manager.streaming_updated.connect(_on_streaming_updated)

	if not _configured:
		return

	_generate_anchors()
	_sync_decor_chunks()


## Loads/unloads landmarks/resource deposits around a global-space point.
func update_streaming(viewer_global_position: Vector3, force: bool = false) -> void:
	if not _configured:
		return
	var local := to_local(viewer_global_position)
	for anchor in _anchors:
		var id: StringName = anchor["id"]
		var radius: float = (
			_content_set.landmark_load_radius
			if anchor["kind"] == KIND_LANDMARK
			else _content_set.resource_load_radius
		)
		var distance := local.distance_to(anchor["position"] as Vector3)
		if distance <= radius:
			if not _loaded.has(id):
				_spawn_anchor(anchor)
		elif _loaded.has(id) and (force or distance > radius * 1.2):
			_despawn_anchor(id)


func clear_content() -> void:
	for node in _loaded.values():
		if is_instance_valid(node):
			if node.get_parent() == self:
				remove_child(node)
			node.queue_free()
	_loaded.clear()
	for container in _decor_chunks.values():
		if is_instance_valid(container):
			if container.get_parent() == self:
				remove_child(container)
			container.queue_free()
	_decor_chunks.clear()
	_anchors.clear()
	_configured = false


## All generated global anchors. Tests use this to verify determinism and
## placement constraints.
func get_anchors() -> Array[Dictionary]:
	return _anchors.duplicate()


func get_anchor_count() -> int:
	return _anchors.size()


func get_loaded_content_count(kind: StringName = &"") -> int:
	var count := 0
	for node in _loaded.values():
		if kind == &"" or node.get_meta("content_kind", &"") == kind:
			count += 1
	return count


func get_loaded_content(kind: StringName = &"") -> Array[Node3D]:
	var result: Array[Node3D] = []
	for node in _loaded.values():
		if kind == &"" or node.get_meta("content_kind", &"") == kind:
			result.append(node)
	return result


func get_decor_chunk_count() -> int:
	return _decor_chunks.size()


func get_loaded_decor_count() -> int:
	var count := 0
	for container in _decor_chunks.values():
		count += container.get_child_count()
	return count


func get_decor_ids() -> PackedStringArray:
	var ids := PackedStringArray()
	for record in get_decor_records():
		ids.append(record["id"])
	return ids


func get_decor_records() -> Array[Dictionary]:
	var records: Array[Dictionary] = []
	for container in _decor_chunks.values():
		for child in container.get_children():
			records.append({
				"id": String(child.get_meta("content_id", &"")),
				"biome_id": child.get_meta("biome_id", &""),
				"position": (child as Node3D).position,
			})
	return records


func _generate_anchors() -> void:
	_anchors.clear()
	_place_spawn_landmark()
	for definition in _content_set.resources:
		_place_spawn_resources(definition)
	for definition in _content_set.landmarks:
		_place_global(definition, KIND_LANDMARK)
	for definition in _content_set.resources:
		_place_global(definition, KIND_RESOURCE)


func _place_spawn_landmark() -> void:
	var definition := _content_set.spawn_landmark
	if definition == null:
		return
	var base := _content_set.spawn_direction.normalized()
	var tangent := _tangent_basis(base)
	var tangent_u: Vector3 = tangent[0]
	var tangent_v: Vector3 = tangent[1]
	var angle := _content_set.spawn_landmark_distance / maxf(
		_config.planet_radius, 0.001
	)
	var fallback: Dictionary = {}
	for step in 8:
		var azimuth := TAU * float(step) / 8.0
		var direction := (
			base * cos(angle)
			+ (tangent_u * cos(azimuth) + tangent_v * sin(azimuth)) * sin(angle)
		).normalized()
		var sample := _evaluate(direction)
		if fallback.is_empty():
			fallback = sample
		if _matches(definition, sample):
			_add_anchor(
				KIND_LANDMARK,
				definition,
				sample,
				StringName("landmark:%s:spawn" % definition.id),
				1.0,
				0.0
			)
			return
	if not fallback.is_empty():
		_add_anchor(
			KIND_LANDMARK,
			definition,
			fallback,
			StringName("landmark:%s:spawn" % definition.id),
			1.0,
			0.0
		)


func _place_spawn_resources(definition: PlanetResourceSpawnDefinition) -> void:
	var rng := _rng_for("spawn_resource", definition.id)
	var base := _content_set.spawn_direction.normalized()
	var tangent := _tangent_basis(base)
	var tangent_u: Vector3 = tangent[0]
	var tangent_v: Vector3 = tangent[1]
	for index in _content_set.spawn_resource_count:
		for _attempt in 80:
			var distance := rng.randf_range(
				_content_set.spawn_resource_radius_min,
				_content_set.spawn_resource_radius_max
			)
			var angle := distance / maxf(_config.planet_radius, 0.001)
			var azimuth := rng.randf_range(0.0, TAU)
			var direction := (
				base * cos(angle)
				+ (
					tangent_u * cos(azimuth)
					+ tangent_v * sin(azimuth)
				) * sin(angle)
			).normalized()
			var sample := _evaluate(direction)
			if not _matches(definition, sample):
				continue
			if _is_too_close(sample["position"], definition.min_spacing):
				continue
			_add_anchor(
				KIND_RESOURCE,
				definition,
				sample,
				StringName(
					"resource:%s:spawn_%d" % [definition.id, index]
				),
				rng.randf_range(definition.scale_min, definition.scale_max),
				rng.randf_range(0.0, TAU)
			)
			break


func _place_global(
	definition,
	kind: StringName
) -> void:
	var rng := _rng_for(kind, definition.id)
	var target: int = definition.count
	var placed := 0
	var attempts := 0
	var max_attempts := target * 80
	while placed < target and attempts < max_attempts:
		attempts += 1
		var direction := _random_direction(rng)
		var sample := _evaluate(direction)
		if not _matches(definition, sample):
			continue
		var biome := sample["biome"] as PlanetBiome
		if biome == null:
			continue
		var density := (
			biome.landmark_density
			if kind == KIND_LANDMARK
			else biome.resource_density
		)
		if rng.randf() > clampf(density, 0.0, 1.0):
			continue
		if _is_too_close(sample["position"], definition.min_spacing):
			continue
		var scale := 1.0
		var yaw := rng.randf_range(0.0, TAU)
		if kind == KIND_RESOURCE:
			scale = rng.randf_range(
				definition.scale_min, definition.scale_max
			)
		_add_anchor(
			kind,
			definition,
			sample,
			StringName("%s:%s:%d" % [kind, definition.id, placed]),
			scale,
			yaw
		)
		placed += 1


func _add_anchor(
	kind: StringName,
	definition,
	sample: Dictionary,
	id: StringName,
	scale: float,
	yaw: float
) -> void:
	_anchors.append({
		"id": id,
		"kind": kind,
		"definition": definition,
		"direction": sample["direction"],
		"position": sample["position"],
		"normal": sample["normal"],
		"biome": sample["biome"],
		"biome_id": sample["biome_id"],
		"elevation": sample["elevation"],
		"slope": sample["slope"],
		"scale": scale,
		"yaw": yaw,
	})


func _spawn_anchor(anchor: Dictionary) -> void:
	var definition = anchor["definition"]
	var node := definition.scene.instantiate() as Node3D
	if node == null:
		return
	node.name = String(anchor["id"]).replace(":", "_")
	if node is ResourceNode:
		var resource_node := node as ResourceNode
		resource_node.definition = definition.resource
		resource_node.persistent_id = anchor["id"]
	elif node is PlanetLandmark:
		(node as PlanetLandmark).landmark_id = anchor["id"]
	node.position = anchor["position"] as Vector3
	node.basis = _basis_for_up(anchor["normal"] as Vector3, anchor["yaw"])
	node.scale = Vector3.ONE * float(anchor["scale"])
	node.set_meta("content_id", anchor["id"])
	node.set_meta("content_kind", anchor["kind"])
	add_child(node)
	_loaded[anchor["id"]] = node


func _despawn_anchor(id: StringName) -> void:
	var node := _loaded.get(id) as Node3D
	if node == null:
		return
	_loaded.erase(id)
	if is_instance_valid(node):
		if node.get_parent() == self:
			remove_child(node)
		node.queue_free()


func _sync_decor_chunks() -> void:
	if not _configured or _chunk_manager == null:
		return
	var active := {}
	for coord in _chunk_manager.get_loaded_coords():
		active[coord] = true

	for coord in _decor_chunks.keys():
		if active.has(coord):
			continue
		var container: Node3D = _decor_chunks[coord]
		_decor_chunks.erase(coord)
		if is_instance_valid(container):
			if container.get_parent() == self:
				remove_child(container)
			container.queue_free()

	for coord in active:
		if _decor_chunks.has(coord):
			continue
		_build_decor_chunk(coord)


func _build_decor_chunk(coord: Vector3i) -> void:
	var container := Node3D.new()
	container.name = "Decor_%d_%d_%d" % [coord.x, coord.y, coord.z]
	add_child(container)
	_decor_chunks[coord] = container

	var max_decor := _content_set.decor_per_chunk_max
	var min_decor := mini(_content_set.decor_per_chunk_min, max_decor)
	if max_decor <= 0 or _content_set.decor.is_empty():
		return

	var rng := _rng_for(
		"decor", StringName("%d:%d:%d" % [coord.x, coord.y, coord.z])
	)
	var target := rng.randi_range(min_decor, max_decor)
	var per_face := maxi(_config.chunks_per_face, 1)
	var span := 2.0 / float(per_face)
	var u0 := -1.0 + float(coord.y) * span
	var v0 := -1.0 + float(coord.z) * span
	var positions: Array[Vector3] = []
	var placed := 0
	var attempts := 0
	while placed < target and attempts < target * 20:
		attempts += 1
		var u := u0 + rng.randf() * span
		var v := v0 + rng.randf() * span
		var direction := PlanetMeshBuilder.face_direction(coord.x, u, v)
		var sample := _evaluate(direction)
		var definition := _choose_decor(sample, rng)
		if definition == null:
			continue
		if _is_within_spawn_clearance(sample["position"]):
			continue
		if _is_too_close(sample["position"], 2.0, false):
			continue
		var close := false
		for position in positions:
			if position.distance_to(sample["position"]) < _content_set.decor_min_spacing:
				close = true
				break
		if close:
			continue

		var node := definition.scene.instantiate() as Node3D
		if node == null:
			continue
		node.name = "%s_%d" % [definition.id, placed]
		node.position = sample["position"] as Vector3
		node.basis = _basis_for_up(
			sample["normal"] as Vector3, rng.randf_range(0.0, TAU)
		)
		node.scale = Vector3.ONE * rng.randf_range(
			definition.scale_min, definition.scale_max
		)
		node.set_meta("content_id", definition.id)
		node.set_meta("content_kind", &"decor")
		node.set_meta("biome_id", sample["biome_id"])
		container.add_child(node)
		positions.append(sample["position"])
		placed += 1


func _choose_decor(
	sample: Dictionary,
	rng: RandomNumberGenerator
) -> PlanetDecorDefinition:
	var biome := sample["biome"] as PlanetBiome
	if biome == null:
		return null
	var candidates: Array = []
	var total := 0.0
	for definition in _content_set.decor:
		if not _matches(definition, sample):
			continue
		var weight := definition.weight * maxf(biome.decoration_density, 0.0)
		if weight <= 0.0:
			continue
		candidates.append([definition, weight])
		total += weight
	if total <= 0.0:
		return null
	var roll := rng.randf() * total
	for candidate in candidates:
		roll -= candidate[1]
		if roll <= 0.0:
			return candidate[0] as PlanetDecorDefinition
	return candidates[candidates.size() - 1][0] as PlanetDecorDefinition


func _evaluate(direction: Vector3) -> Dictionary:
	var d := direction.normalized()
	var sample := _biome_map.sample(d)
	var normal := PlanetMeshBuilder.surface_normal(_config, d, _noise)
	var slope := rad_to_deg(acos(clampf(normal.dot(d), -1.0, 1.0)))
	return {
		"direction": d,
		"position": _body.get_surface_point(d),
		"normal": normal,
		"biome": sample["biome"],
		"biome_id": sample["biome_id"],
		"elevation": sample["elevation"],
		"slope": slope,
	}


func _matches(definition, sample: Dictionary) -> bool:
	if (
		sample["elevation"] < definition.elevation_min
		or sample["elevation"] > definition.elevation_max
		or sample["slope"] > definition.max_slope_degrees
	):
		return false
	if definition.biome_tags.is_empty():
		return true
	var biome := sample["biome"] as PlanetBiome
	if biome == null:
		return false
	for tag in definition.biome_tags:
		if biome.spawn_tags.has(tag):
			return true
	return false


func _is_within_spawn_clearance(position: Vector3) -> bool:
	if _content_set.spawn_clear_radius <= 0.0:
		return false
	var spawn_point := _body.get_surface_point(
		_content_set.spawn_direction.normalized()
	)
	return position.distance_to(spawn_point) < _content_set.spawn_clear_radius


func _is_too_close(
	position: Vector3,
	minimum: float,
	respect_other_spacing: bool = true
) -> bool:
	if minimum <= 0.0:
		return false
	for anchor in _anchors:
		var spacing := minimum
		if respect_other_spacing:
			var other_definition = anchor["definition"]
			spacing = maxf(spacing, other_definition.min_spacing)
		if spacing <= 0.0:
			continue
		if position.distance_to(anchor["position"] as Vector3) < spacing:
			return true
	return false


func _random_direction(rng: RandomNumberGenerator) -> Vector3:
	var y := rng.randf_range(-1.0, 1.0)
	var radius := sqrt(maxf(0.0, 1.0 - y * y))
	var angle := rng.randf_range(0.0, TAU)
	return Vector3(cos(angle) * radius, y, sin(angle) * radius).normalized()


func _rng_for(kind: String, key: StringName) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%d:%s:%s" % [_config.world_seed, kind, key])
	return rng


func _tangent_basis(up: Vector3) -> Array[Vector3]:
	var reference := Vector3.RIGHT
	if absf(up.dot(reference)) > 0.95:
		reference = Vector3.FORWARD
	var tangent_u := up.cross(reference).normalized()
	var tangent_v := up.cross(tangent_u).normalized()
	return [tangent_u, tangent_v]


func _basis_for_up(up: Vector3, yaw: float) -> Basis:
	var reference := Vector3.RIGHT
	if absf(up.dot(reference)) > 0.95:
		reference = Vector3.FORWARD
	var forward := up.cross(reference).normalized()
	var right := forward.cross(up).normalized()
	var basis := Basis(right, up, -forward)
	if yaw != 0.0:
		basis = basis.rotated(up, yaw)
	return basis.orthonormalized()


func _find_viewer() -> Node3D:
	if not is_inside_tree():
		return null
	return get_tree().get_first_node_in_group("players") as Node3D


func _on_streaming_updated(_loaded_count: int, _collision_count: int) -> void:
	_sync_decor_chunks()
