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
var _decor_records: Dictionary = {}  # Vector3i -> Array[Dictionary]
var _decor_meshes: Dictionary = {}  # StringName -> Mesh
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
	_decor_records.clear()
	_decor_meshes.clear()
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
	for records in _decor_records.values():
		count += (records as Array).size()
	return count


func get_decor_ids() -> PackedStringArray:
	var ids := PackedStringArray()
	for record in get_decor_records():
		ids.append(String(record["id"]))
	return ids


func get_decor_records() -> Array[Dictionary]:
	var records: Array[Dictionary] = []
	for chunk_records in _decor_records.values():
		for record in chunk_records:
			records.append(record)
	return records


func get_decor_batches() -> Array[MultiMeshInstance3D]:
	var batches: Array[MultiMeshInstance3D] = []
	for container in _decor_chunks.values():
		for child in container.get_children():
			if child is MultiMeshInstance3D:
				batches.append(child as MultiMeshInstance3D)
	return batches


func get_decor_collision_count() -> int:
	var count := 0
	for container in _decor_chunks.values():
		for child in container.get_children():
			if child is StaticBody3D:
				count += child.get_child_count()
	return count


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
		_decor_records.erase(coord)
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
	var records: Array[Dictionary] = []
	_decor_records[coord] = records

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

		var scale := rng.randf_range(definition.scale_min, definition.scale_max)
		var transform := _decor_transform(
			sample, rng.randf_range(0.0, TAU), scale
		)
		records.append({
			"id": definition.id,
			"biome_id": sample["biome_id"],
			"position": sample["position"],
			"normal": sample["normal"],
			"scale": scale,
			"transform": transform,
			"definition": definition,
		})
		positions.append(sample["position"])
		placed += 1

	if records.is_empty():
		return
	_build_decor_batches(container, records)


func _build_decor_batches(
	container: Node3D,
	records: Array[Dictionary]
) -> void:
	var groups := {}
	for record in records:
		var definition: PlanetDecorDefinition = record["definition"]
		if not groups.has(definition.id):
			groups[definition.id] = []
		groups[definition.id].append(record)

	for id in groups:
		var group: Array = groups[id]
		var definition: PlanetDecorDefinition = group[0]["definition"]
		var mesh := _get_decor_mesh(definition)
		if mesh != null:
			var visibility := definition.visibility_distance
			if visibility <= 0.0:
				visibility = 1000000.0
			var near_end := minf(_content_set.decor_near_distance, visibility)
			_add_decor_batch(container, definition, mesh, group, 0.0, near_end)
			if visibility > near_end + 0.01:
				var far: Array[Dictionary] = []
				var stride := maxi(_content_set.decor_far_stride, 2)
				for index in range(0, group.size(), stride):
					far.append(group[index])
				if not far.is_empty():
					_add_decor_batch(
						container, definition, mesh, far, near_end, visibility
					)
		if definition.collision_radius > 0.0:
			_add_decor_collisions(container, definition, group)


func _add_decor_batch(
	container: Node3D,
	definition: PlanetDecorDefinition,
	mesh: Mesh,
	records: Array,
	range_begin: float,
	range_end: float
) -> void:
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = mesh
	multimesh.instance_count = records.size()
	for index in records.size():
		multimesh.set_instance_transform(
			index, records[index]["transform"] as Transform3D
		)

	var node := MultiMeshInstance3D.new()
	node.name = "Batch_%s_%s" % [
		definition.id, "far" if range_begin > 0.0 else "near"
	]
	node.multimesh = multimesh
	node.cast_shadow = (
		GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		if definition.cast_shadow
		else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	)
	if range_begin > 0.0:
		node.visibility_range_begin = range_begin
	if range_end > 0.0:
		node.visibility_range_end = range_end
	node.set_meta("content_id", definition.id)
	node.set_meta("content_kind", &"decor")
	node.set_meta("lod", "far" if range_begin > 0.0 else "near")
	container.add_child(node)


func _add_decor_collisions(
	container: Node3D,
	definition: PlanetDecorDefinition,
	records: Array
) -> void:
	var body := StaticBody3D.new()
	body.name = "Collision_%s" % definition.id
	body.set_meta("content_kind", &"decor_collision")
	container.add_child(body)
	for record in records:
		var transform := record["transform"] as Transform3D
		var scale := float(record["scale"])
		var shape := SphereShape3D.new()
		shape.radius = definition.collision_radius * scale
		var collision := CollisionShape3D.new()
		collision.shape = shape
		collision.transform = Transform3D(
			Basis.IDENTITY, transform * definition.collision_offset
		)
		body.add_child(collision)


func _decor_transform(
	sample: Dictionary,
	yaw: float,
	scale: float
) -> Transform3D:
	var basis := _basis_for_up(sample["normal"] as Vector3, yaw)
	basis = basis.scaled(Vector3.ONE * scale)
	return Transform3D(basis, sample["position"] as Vector3)


func _get_decor_mesh(definition: PlanetDecorDefinition) -> Mesh:
	if _decor_meshes.has(definition.id):
		return _decor_meshes[definition.id] as Mesh
	var mesh := _bake_decor_mesh(definition.scene)
	_decor_meshes[definition.id] = mesh
	return mesh


func _bake_decor_mesh(scene: PackedScene) -> ArrayMesh:
	if scene == null:
		return null
	var root := scene.instantiate()
	var parts: Array[Dictionary] = []
	_collect_mesh_parts(root, Transform3D.IDENTITY, parts)
	var output := ArrayMesh.new()
	for part in parts:
		var source: Mesh = part["mesh"]
		var surface: int = part["surface"]
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		tool.append_from(source, surface, part["transform"] as Transform3D)
		var material: Material = part["material"]
		if material == null:
			material = source.surface_get_material(surface)
		if material != null:
			tool.set_material(material)
		tool.commit(output)
	root.free()
	return output if output.get_surface_count() > 0 else null


func _collect_mesh_parts(
	node: Node,
	parent_transform: Transform3D,
	parts: Array[Dictionary]
) -> void:
	var transform := parent_transform
	if node is Node3D:
		transform = parent_transform * (node as Node3D).transform
	if node is MeshInstance3D:
		var instance := node as MeshInstance3D
		if instance.mesh != null:
			for surface in instance.mesh.get_surface_count():
				parts.append({
					"mesh": instance.mesh,
					"surface": surface,
					"transform": transform,
					"material": instance.material_override,
				})
	for child in node.get_children():
		_collect_mesh_parts(child, transform, parts)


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


## Save/restore ---------------------------------------------------------------

## Collects mutable state from currently loaded content.
func get_mutable_state() -> Dictionary:
	var state: Dictionary = {"landmarks": {}, "resources": {}}
	for node in _loaded.values():
		var kind: StringName = node.get_meta("content_kind", &"")
		var id: StringName = node.get_meta("content_id", &"")
		if kind == KIND_LANDMARK and node is PlanetLandmark:
			var landmark := node as PlanetLandmark
			state["landmarks"][id] = {
				"visited": landmark.visited,
				"scan_count": landmark.scan_count,
			}
		elif kind == KIND_RESOURCE and node is ResourceNode:
			var resource := node as ResourceNode
			state["resources"][id] = {
				"available_quantity": resource.available_quantity,
				"respawn_left": resource._respawn_left,
			}
	return state


## Applies saved mutable state to existing loaded content.
func apply_mutable_state(state: Dictionary) -> void:
	if state == null or state.is_empty():
		return
	var landmark_state: Dictionary = state.get("landmarks", {})
	var resource_state: Dictionary = state.get("resources", {})
	for node in _loaded.values():
		var kind: StringName = node.get_meta("content_kind", &"")
		var id: StringName = node.get_meta("content_id", &"")
		if kind == KIND_LANDMARK and node is PlanetLandmark:
			if landmark_state.has(id):
				var data: Dictionary = landmark_state[id]
				var landmark := node as PlanetLandmark
				landmark.visited = data.get("visited", false)
				landmark.scan_count = data.get("scan_count", 0)
		elif kind == KIND_RESOURCE and node is ResourceNode:
			if resource_state.has(id):
				var data: Dictionary = resource_state[id]
				var resource := node as ResourceNode
				resource.available_quantity = data.get("available_quantity", -1)
				resource._respawn_left = data.get("respawn_left", 0.0)
				resource._update_label()
				if resource.available_quantity <= 0:
					resource.visible = false
				else:
					resource.visible = true

