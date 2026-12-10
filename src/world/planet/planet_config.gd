## Deterministic parameters for the spherical planet.
##
## Identical seed and parameters must reproduce identical terrain. Bump
## `generation_version` whenever the cube mapping, noise or displacement
## changes in a way that would alter generated geometry or invalidate saves.
##
## See docs/PLANET.md.
class_name PlanetConfig
extends Resource

@export_group("Generation")
## Bumped when a change makes old terrain or saves incompatible.
@export var generation_version: int = 1
## Deterministic world seed.
@export var world_seed: int = 1337

@export_group("Shape")
## Base radius from the planet centre, in metres.
@export var planet_radius: float = 500.0
## Full-mesh cells per cube-face edge, used by the Phase 1 builder and tests.
## Streamed chunks use `chunks_per_face * chunk_resolution` instead.
@export_range(1, 256, 1) var resolution: int = 32

@export_group("Chunks")
## Fixed chunks per cube-face edge. A face is split into this many by this many.
@export_range(1, 64, 1) var chunks_per_face: int = 4
## Grid cells per chunk edge. Each chunk is sampled at (chunk_resolution + 1)^2
## vertices.
@export_range(1, 64, 1) var chunk_resolution: int = 8

@export_group("Terrain")
## Peak displacement above and below the base radius, in metres.
@export var terrain_amplitude: float = 12.0
## Noise frequency in direction space.
@export var noise_frequency: float = 1.2
## Fractal octaves for the Phase 1 prototype layer.
@export_range(1, 8, 1) var noise_octaves: int = 3

## Resolution of the sampled chunk grid across one whole cube face.
func chunked_face_resolution() -> int:
	return maxi(chunks_per_face, 1) * maxi(chunk_resolution, 1)


## Stable hash of everything that changes generated geometry. Store this in
## save data so a regenerated world can be rejected when it no longer matches.
func fingerprint() -> String:
	var text := "%d:%d:%d:%d:%d:%.4f:%.4f:%.4f:%d" % [
		generation_version,
		world_seed,
		resolution,
		chunks_per_face,
		chunk_resolution,
		planet_radius,
		terrain_amplitude,
		noise_frequency,
		noise_octaves,
	]
	return text.md5_text()
