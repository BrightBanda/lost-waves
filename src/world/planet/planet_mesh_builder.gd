## Builds a welded cube-sphere mesh with deterministic radial displacement.
##
## Six cube faces are subdivided, projected onto the unit sphere and displaced
## by `PlanetTerrainNoise`. Shared face edges and corners reuse the same vertex
## (welded by direction), so smooth normals stay continuous across boundaries.
##
## `build*` methods produce the Phase 1 full-planet mesh used by reference
## tests. `build_chunk` produces one fixed-resolution chunk in chunk-local
## space; `PlanetChunkManager` streams those. See docs/PLANET.md.
class_name PlanetMeshBuilder
extends RefCounted

## Directions are quantised at 1e-5 before welding. Adjacent faces compute
## shared edge points from the same parameters, so they land on the same key.
const WELD_SCALE := 100000.0

## Direction-space step used for the finite-difference surface normal.
const NORMAL_EPSILON := 0.0005

## Cube faces as [centre direction, u axis, v axis]. `cross(u, v)` points
## outward, which gives every quad a consistent outward winding.
const FACES := [
	[Vector3(1.0, 0.0, 0.0), Vector3(0.0, 0.0, -1.0), Vector3(0.0, 1.0, 0.0)],
	[Vector3(-1.0, 0.0, 0.0), Vector3(0.0, 0.0, 1.0), Vector3(0.0, 1.0, 0.0)],
	[Vector3(0.0, 1.0, 0.0), Vector3(1.0, 0.0, 0.0), Vector3(0.0, 0.0, -1.0)],
	[Vector3(0.0, -1.0, 0.0), Vector3(1.0, 0.0, 0.0), Vector3(0.0, 0.0, 1.0)],
	[Vector3(0.0, 0.0, 1.0), Vector3(1.0, 0.0, 0.0), Vector3(0.0, 1.0, 0.0)],
	[Vector3(0.0, 0.0, -1.0), Vector3(-1.0, 0.0, 0.0), Vector3(0.0, 1.0, 0.0)],
]


## Builds geometry at the config's visual resolution.
static func build(config: PlanetConfig) -> Dictionary:
	return build_at_resolution(config, config.resolution)


## Builds geometry at an arbitrary face resolution. Used by tests and by the
## collision mesh when it differs from the visual mesh.
static func build_at_resolution(config: PlanetConfig, resolution: int) -> Dictionary:
	assert(config != null, "PlanetMeshBuilder needs a PlanetConfig.")
	assert(config.planet_radius > 0.0, "Planet radius must be positive.")
	assert(config.terrain_amplitude < config.planet_radius, "Terrain amplitude must be smaller than the planet radius.")

	var noise := PlanetTerrainNoise.new(config)
	var res: int = maxi(resolution, 1)
	var row: int = res + 1

	var vertices := PackedVector3Array()
	var indices := PackedInt32Array()
	var welded := {}  # Vector3i direction key -> vertex index

	for face in FACES:
		var centre: Vector3 = face[0]
		var axis_u: Vector3 = face[1]
		var axis_v: Vector3 = face[2]
		var grid := PackedInt32Array()
		grid.resize(row * row)

		for j in row:
			var sv := (float(j) / float(res)) * 2.0 - 1.0
			for i in row:
				var su := (float(i) / float(res)) * 2.0 - 1.0
				var direction := (centre + axis_u * su + axis_v * sv).normalized()
				var key := _weld_key(direction)
				if not welded.has(key):
					var radius: float = config.planet_radius + noise.height_at(direction)
					welded[key] = vertices.size()
					vertices.append(direction * radius)
				grid[j * row + i] = welded[key]

		var flip := _needs_flip(vertices, grid, row)
		for j in res:
			for i in res:
				var p00 := grid[j * row + i]
				var p10 := grid[j * row + i + 1]
				var p01 := grid[(j + 1) * row + i]
				var p11 := grid[(j + 1) * row + i + 1]
				if flip:
					indices.append(p00)
					indices.append(p01)
					indices.append(p10)
					indices.append(p10)
					indices.append(p01)
					indices.append(p11)
				else:
					indices.append(p00)
					indices.append(p10)
					indices.append(p01)
					indices.append(p10)
					indices.append(p11)
					indices.append(p01)

	var normals := _compute_normals(vertices, indices)

	# Godot treats clockwise triangles as front faces. The quads above are wound
	# counter-clockwise around the outward normal, so normals are computed first
	# and every triangle is then reversed for rendering and one-sided collision.
	for k in range(0, indices.size(), 3):
		var swap := indices[k + 1]
		indices[k + 1] = indices[k + 2]
		indices[k + 2] = swap

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices

	var collision_faces := PackedVector3Array()
	collision_faces.resize(indices.size())
	for k in indices.size():
		collision_faces[k] = vertices[indices[k]]

	return {
		"vertices": vertices,
		"normals": normals,
		"indices": indices,
		"arrays": arrays,
		"collision_faces": collision_faces,
		"fingerprint": config.fingerprint(),
	}


## Cube direction for a face-local coordinate. `u` and `v` are in [-1, 1].
static func face_direction(face: int, u: float, v: float) -> Vector3:
	assert(face >= 0 and face < FACES.size(), "Invalid cube face.")
	var face_data: Array = FACES[face]
	var centre := face_data[0] as Vector3
	var axis_u := face_data[1] as Vector3
	var axis_v := face_data[2] as Vector3
	return (centre + axis_u * u + axis_v * v).normalized()


## Public direction-only surface normal. Landmark, resource and decor placement
## use this so props sit flush with the same normals the terrain uses.
static func surface_normal(
	config: PlanetConfig,
	direction: Vector3,
	noise: PlanetTerrainNoise = null
) -> Vector3:
	var field := noise if noise != null else PlanetTerrainNoise.new(config)
	return _surface_normal(config, direction, field)


## Displaced surface point for a direction. Pass an existing noise instance to
## avoid rebuilding the seeded noise field while streaming chunks.
static func surface_point(
	config: PlanetConfig,
	direction: Vector3,
	noise: PlanetTerrainNoise = null
) -> Vector3:
	var field := noise if noise != null else PlanetTerrainNoise.new(config)
	var dir := direction.normalized()
	return dir * (config.planet_radius + field.height_at(dir))


## Builds one fixed-resolution chunk in planet-local space.
##
## `coord` is (face index, chunk x, chunk y). The returned `origin` is the
## displaced surface point at the chunk centre, and `vertices` are relative to
## it, which keeps precision high and gives the mesh a tight local AABB.
static func build_chunk(
	config: PlanetConfig,
	coord: Vector3i,
	noise: PlanetTerrainNoise = null,
	biome_map: PlanetBiomeMap = null
) -> Dictionary:
	assert(config != null, "PlanetMeshBuilder needs a PlanetConfig.")
	assert(config.planet_radius > 0.0, "Planet radius must be positive.")
	assert(
		config.terrain_amplitude < config.planet_radius,
		"Terrain amplitude must be smaller than the planet radius."
	)

	var per_face := maxi(config.chunks_per_face, 1)
	var face := coord.x
	var chunk_x := coord.y
	var chunk_y := coord.z
	assert(face >= 0 and face < FACES.size(), "Invalid chunk face.")
	assert(chunk_x >= 0 and chunk_x < per_face, "Invalid chunk x coordinate.")
	assert(chunk_y >= 0 and chunk_y < per_face, "Invalid chunk y coordinate.")

	var field := noise if noise != null else PlanetTerrainNoise.new(config)
	var res := maxi(config.chunk_resolution, 1)
	var row := res + 1
	var span := 2.0 / float(per_face)
	var u0 := -1.0 + float(chunk_x) * span
	var v0 := -1.0 + float(chunk_y) * span

	var origin_direction := face_direction(
		face, u0 + span * 0.5, v0 + span * 0.5
	)
	var origin := surface_point(config, origin_direction, field)

	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var grid := PackedInt32Array()
	vertices.resize(row * row)
	normals.resize(row * row)
	grid.resize(row * row)

	for j in row:
		var v := v0 + span * float(j) / float(res)
		for i in row:
			var u := u0 + span * float(i) / float(res)
			var direction := face_direction(face, u, v)
			var index := j * row + i
			vertices[index] = surface_point(config, direction, field) - origin
			normals[index] = _surface_normal(config, direction, field)
			grid[index] = index

	var indices := PackedInt32Array()
	var cell_biomes: Array[StringName] = []
	cell_biomes.resize(res * res)
	var flip := _needs_flip(vertices, grid, row, origin)
	for j in res:
		for i in res:
			var p00 := grid[j * row + i]
			var p10 := grid[j * row + i + 1]
			var p01 := grid[(j + 1) * row + i]
			var p11 := grid[(j + 1) * row + i + 1]
			if biome_map != null:
				var cell_direction := face_direction(
					face,
					u0 + span * (float(i) + 0.5) / float(res),
					v0 + span * (float(j) + 0.5) / float(res)
				)
				var cell_biome := biome_map.biome_at(cell_direction)
				cell_biomes[j * res + i] = (
					cell_biome.id if cell_biome != null else &""
				)
			if flip:
				indices.append(p00)
				indices.append(p01)
				indices.append(p10)
				indices.append(p10)
				indices.append(p01)
				indices.append(p11)
			else:
				indices.append(p00)
				indices.append(p10)
				indices.append(p01)
				indices.append(p10)
				indices.append(p11)
				indices.append(p01)

	# Godot treats clockwise triangles as front faces. The indices above are
	# wound counter-clockwise around the outward normal, so reverse every
	# triangle for rendering and one-sided collision. Normals are already
	# direction-based and outward, so they are not recomputed here.
	for k in range(0, indices.size(), 3):
		var swap := indices[k + 1]
		indices[k + 1] = indices[k + 2]
		indices[k + 2] = swap

	var surface_indices := {}
	if biome_map != null:
		# Each cell emitted exactly six indices, so slice the reversed stream
		# into one surface per biome present in this chunk.
		for cell in res * res:
			var biome_id := cell_biomes[cell]
			var surface: PackedInt32Array = surface_indices.get(
				biome_id, PackedInt32Array()
			)
			surface.append_array(indices.slice(cell * 6, cell * 6 + 6))
			surface_indices[biome_id] = surface

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices

	var collision_faces := PackedVector3Array()
	collision_faces.resize(indices.size())
	for k in indices.size():
		collision_faces[k] = vertices[indices[k]]

	var result := {
		"coord": coord,
		"origin": origin,
		"vertices": vertices,
		"normals": normals,
		"indices": indices,
		"arrays": arrays,
		"collision_faces": collision_faces,
		"fingerprint": config.fingerprint(),
	}
	if not surface_indices.is_empty():
		result["surface_indices"] = surface_indices
	return result


## Direction-only normal, so neighbouring chunks and cube faces compute exactly
## the same normal on shared edge vertices.
static func _surface_normal(
	config: PlanetConfig,
	direction: Vector3,
	noise: PlanetTerrainNoise
) -> Vector3:
	var dir := direction.normalized()
	var reference := Vector3.UP
	if absf(dir.dot(reference)) > 0.9:
		reference = Vector3.RIGHT
	var tangent_u := dir.cross(reference)
	if tangent_u.length_squared() < 0.000001:
		tangent_u = dir.cross(Vector3.FORWARD)
	tangent_u = tangent_u.normalized()
	var tangent_v := dir.cross(tangent_u).normalized()

	var du := surface_point(
		config, (dir + tangent_u * NORMAL_EPSILON).normalized(), noise
	) - surface_point(
		config, (dir - tangent_u * NORMAL_EPSILON).normalized(), noise
	)
	var dv := surface_point(
		config, (dir + tangent_v * NORMAL_EPSILON).normalized(), noise
	) - surface_point(
		config, (dir - tangent_v * NORMAL_EPSILON).normalized(), noise
	)
	var normal := du.cross(dv)
	if normal.length_squared() < 0.000000001:
		return dir
	return normal.normalized()


## True when the face's first quad is wound inward, so every triangle on that
## face must be emitted in reverse order. `offset` lets chunk-local vertices use
## the same outward test as full-mesh vertices.
static func _needs_flip(
	vertices: PackedVector3Array,
	grid: PackedInt32Array,
	row: int,
	offset: Vector3 = Vector3.ZERO
) -> bool:
	var a := offset + vertices[grid[0]]
	var b := offset + vertices[grid[1]]
	var c := offset + vertices[grid[row]]
	var normal := (b - a).cross(c - a)
	return normal.dot(a.normalized()) < 0.0


## Area-weighted smooth vertex normals. Welded edge vertices therefore receive
## contributions from both adjacent faces and never show a lighting seam.
static func _compute_normals(
	vertices: PackedVector3Array,
	indices: PackedInt32Array
) -> PackedVector3Array:
	var normals := PackedVector3Array()
	normals.resize(vertices.size())

	for k in range(0, indices.size(), 3):
		var ia := indices[k]
		var ib := indices[k + 1]
		var ic := indices[k + 2]
		var normal := (vertices[ib] - vertices[ia]).cross(vertices[ic] - vertices[ia])
		normals[ia] = normals[ia] + normal
		normals[ib] = normals[ib] + normal
		normals[ic] = normals[ic] + normal

	for i in normals.size():
		if normals[i].length_squared() > 0.0:
			normals[i] = normals[i].normalized()
		else:
			normals[i] = vertices[i].normalized()

	return normals


static func _weld_key(direction: Vector3) -> Vector3i:
	return Vector3i(
		roundi(direction.x * WELD_SCALE),
		roundi(direction.y * WELD_SCALE),
		roundi(direction.z * WELD_SCALE)
	)
