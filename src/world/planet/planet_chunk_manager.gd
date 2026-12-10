## Streams fixed-resolution `PlanetChunk`s around a viewer.
##
## Chunks are keyed by `Vector3i(face, chunk_x, chunk_y)` and built from global
## planet directions, so their shared edge positions and normals match. Visual
## chunks are loaded within `load_radius` chunk spans; collision is created only
## for chunks within `collision_radius`. Nothing is rebuilt while the viewer
## remains in the same chunk. See docs/PLANET.md.
class_name PlanetChunkManager
extends Node3D

signal streaming_updated(loaded_count: int, collision_count: int)

## Visual chunks kept around the viewer, in approximate chunk spans.
@export_range(0, 8, 1) var load_radius: int = 2
## Chunks within this many spans of the viewer get collision.
@export_range(0, 8, 1) var collision_radius: int = 1
## How often an automatic viewer update is attempted, in seconds.
@export var stream_interval: float = 0.2
## Optional explicit viewer. When empty, the `players` group is used.
@export var viewer_path: NodePath

var config: PlanetConfig
var collision_enabled: bool = true
var biome_map: PlanetBiomeMap

var _chunks: Dictionary = {}  # Vector3i -> PlanetChunk
var _noise: PlanetTerrainNoise
var _material: Material
var _biome_materials: Dictionary = {}  # StringName -> Material
var _viewer: Node3D
var _all_coords: Array[Vector3i] = []
var _centres: Dictionary = {}  # Vector3i -> planet-local surface point
var _chunk_span: float = 1.0
var _last_viewer_coord: Vector3i = Vector3i(-1, -1, -1)
var _stream_timer: float = 0.0


func configure(
	value: PlanetConfig,
	material: Material = null,
	enable_collision: bool = true,
	biomes: PlanetBiomeMap = null,
	biome_materials: Dictionary = {}
) -> void:
	clear_all()
	config = value
	_material = material
	collision_enabled = enable_collision
	biome_map = biomes
	_biome_materials = biome_materials.duplicate()
	_noise = PlanetTerrainNoise.new(config) if config != null else null
	_build_lookup()
	_last_viewer_coord = Vector3i(-1, -1, -1)


func _physics_process(delta: float) -> void:
	if config == null or not is_inside_tree():
		return

	_stream_timer -= delta
	if _stream_timer > 0.0:
		return
	_stream_timer = maxf(stream_interval, 0.0)

	if _viewer == null or not is_instance_valid(_viewer):
		_viewer = _find_viewer()
	if _viewer != null:
		update_streaming(_viewer.global_position)


## Sets an explicit viewer instead of relying on the `players` group.
func set_viewer(viewer: Node3D) -> void:
	_viewer = viewer


## Loads/unloads chunks and updates collision around a global-space point.
## Returns true when the active chunk set changed.
func update_streaming(viewer_global_position: Vector3, force: bool = false) -> bool:
	if config == null or _noise == null:
		return false

	var local := to_local(viewer_global_position)
	var nearest := _nearest_coord(local)
	if not force and nearest == _last_viewer_coord:
		return false
	_last_viewer_coord = nearest

	var load_set := {}
	var collision_set := {}
	var load_distance := (float(load_radius) + 0.75) * _chunk_span
	var collision_distance := (
		(float(collision_radius) + 0.75) * _chunk_span
	)

	for coord in _all_coords:
		var distance := local.distance_to(_centres[coord])
		if distance <= load_distance or coord == nearest:
			load_set[coord] = true
		if collision_enabled and distance <= collision_distance:
			collision_set[coord] = true

	# Collision chunks must also be visual chunks.
	for coord in collision_set.keys():
		load_set[coord] = true
	if collision_enabled:
		collision_set[nearest] = true

	var changed := false
	for coord in _chunks.keys():
		if load_set.has(coord):
			continue
		var chunk := _chunks[coord] as PlanetChunk
		_chunks.erase(coord)
		remove_child(chunk)
		chunk.release()
		changed = true

	for coord in _all_coords:
		if not load_set.has(coord) or _chunks.has(coord):
			continue
		var chunk := PlanetChunk.new()
		chunk.name = "Chunk_%d_%d_%d" % [coord.x, coord.y, coord.z]
		var data := PlanetMeshBuilder.build_chunk(
			config, coord, _noise, biome_map
		)
		chunk.build(data, _material, _biome_materials)
		add_child(chunk)
		_chunks[coord] = chunk
		changed = true

	for coord in _chunks.keys():
		var chunk := _chunks[coord] as PlanetChunk
		if collision_set.has(coord):
			chunk.ensure_collision()
		else:
			chunk.clear_collision()

	if changed:
		streaming_updated.emit(get_loaded_count(), get_collision_count())
	return changed


func clear_all() -> void:
	for coord in _chunks.keys():
		var chunk := _chunks[coord] as PlanetChunk
		remove_child(chunk)
		chunk.release()
	_chunks.clear()
	_all_coords.clear()
	_centres.clear()
	_last_viewer_coord = Vector3i(-1, -1, -1)


func is_loaded(coord: Vector3i) -> bool:
	return _chunks.has(coord)


func get_chunk(coord: Vector3i) -> PlanetChunk:
	return _chunks.get(coord) as PlanetChunk


func get_loaded_count() -> int:
	return _chunks.size()


func get_collision_count() -> int:
	var count := 0
	for chunk in _chunks.values():
		if (chunk as PlanetChunk).collision_built:
			count += 1
	return count


func get_loaded_coords() -> Array[Vector3i]:
	var result: Array[Vector3i] = []
	for coord in _all_coords:
		if _chunks.has(coord):
			result.append(coord)
	return result


func get_loaded_chunks() -> Array[PlanetChunk]:
	var result: Array[PlanetChunk] = []
	for coord in _all_coords:
		if _chunks.has(coord):
			result.append(_chunks[coord] as PlanetChunk)
	return result


func get_stats() -> Dictionary:
	var vertices := 0
	var triangles := 0
	for chunk in get_loaded_chunks():
		var result := chunk.result
		if result.is_empty():
			continue
		vertices += (result["vertices"] as PackedVector3Array).size()
		triangles += (result["indices"] as PackedInt32Array).size() / 3
	return {
		"chunks": _chunks.size(),
		"collision_chunks": get_collision_count(),
		"vertices": vertices,
		"triangles": triangles,
	}


func _build_lookup() -> void:
	_all_coords.clear()
	_centres.clear()
	if config == null or _noise == null:
		return

	var per_face := maxi(config.chunks_per_face, 1)
	var span := 2.0 / float(per_face)
	_chunk_span = (PI * 0.5 * config.planet_radius) / float(per_face)

	for face in PlanetMeshBuilder.FACES.size():
		for chunk_y in per_face:
			for chunk_x in per_face:
				var coord := Vector3i(face, chunk_x, chunk_y)
				_all_coords.append(coord)
				var u := -1.0 + (float(chunk_x) + 0.5) * span
				var v := -1.0 + (float(chunk_y) + 0.5) * span
				var direction := PlanetMeshBuilder.face_direction(face, u, v)
				_centres[coord] = PlanetMeshBuilder.surface_point(
					config, direction, _noise
				)


func _nearest_coord(local: Vector3) -> Vector3i:
	var nearest := Vector3i(-1, -1, -1)
	var best := INF
	for coord in _all_coords:
		var distance := local.distance_squared_to(_centres[coord])
		if distance < best:
			best = distance
			nearest = coord
	return nearest


func _find_viewer() -> Node3D:
	if not viewer_path.is_empty():
		var node := get_node_or_null(viewer_path)
		if node is Node3D:
			return node as Node3D
	if not is_inside_tree():
		return null
	return get_tree().get_first_node_in_group("players") as Node3D
