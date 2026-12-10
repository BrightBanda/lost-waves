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
## Maximum radial displacement from the base radius, in metres. Layer weights
## are normalised, so the combined height stays within this band.
@export var terrain_amplitude: float = 12.0

@export_group("Continental layer")
## Broad uplift and depression frequency in direction space.
@export var continental_frequency: float = 0.7
@export_range(1, 8, 1) var continental_octaves: int = 4
## Relative contribution of broad continental uplift.
@export_range(0.0, 1.0, 0.01) var continental_weight: float = 0.55

@export_group("Mountain layer")
## Frequency of the ridged ranges.
@export var mountain_frequency: float = 2.4
@export_range(1, 8, 1) var mountain_octaves: int = 4
## Relative contribution of ridged mountain ranges.
@export_range(0.0, 1.0, 0.01) var mountain_weight: float = 0.30
## Continental height where mountains start appearing.
@export_range(-1.0, 1.0, 0.01) var mountain_mask_start: float = 0.0
## Continental height where the mountain mask reaches full strength.
@export_range(-1.0, 1.0, 0.01) var mountain_mask_end: float = 0.55

@export_group("Detail layer")
## Small-scale surface variation frequency.
@export var detail_frequency: float = 6.0
@export_range(1, 8, 1) var detail_octaves: int = 2
## Relative contribution of fine surface detail.
@export_range(0.0, 1.0, 0.01) var detail_weight: float = 0.15

@export_group("Biomes")
## Frequency of the temperature variation field in direction space.
@export var temperature_frequency: float = 0.9
@export_range(1, 8, 1) var temperature_octaves: int = 3
## How much temperature noise can shift the latitude baseline.
@export_range(0.0, 1.0, 0.01) var temperature_noise_strength: float = 0.15
## Frequency of the moisture variation field in direction space.
@export var moisture_frequency: float = 1.1
@export_range(1, 8, 1) var moisture_octaves: int = 3
## How much moisture noise moves around the neutral 0.5 value.
@export_range(0.0, 1.0, 0.01) var moisture_noise_strength: float = 0.5
## Temperature drop from equator (0) to pole (1).
@export_range(0.0, 2.0, 0.01) var latitude_temperature_falloff: float = 1.15
## Extra temperature drop at the highest terrain relative to sea level.
@export_range(0.0, 1.0, 0.01) var altitude_temperature_falloff: float = 0.35

## Resolution of the sampled chunk grid across one whole cube face.
func chunked_face_resolution() -> int:
	return maxi(chunks_per_face, 1) * maxi(chunk_resolution, 1)


## Stable hash of everything that changes generated geometry. Store this in
## save data so a regenerated world can be rejected when it no longer matches.
func fingerprint() -> String:
	var parts := [
		generation_version,
		world_seed,
		resolution,
		chunks_per_face,
		chunk_resolution,
		planet_radius,
		terrain_amplitude,
		continental_frequency,
		continental_octaves,
		continental_weight,
		mountain_frequency,
		mountain_octaves,
		mountain_weight,
		mountain_mask_start,
		mountain_mask_end,
		detail_frequency,
		detail_octaves,
		detail_weight,
		temperature_frequency,
		temperature_octaves,
		temperature_noise_strength,
		moisture_frequency,
		moisture_octaves,
		moisture_noise_strength,
		latitude_temperature_falloff,
		altitude_temperature_falloff,
	]
	var text := ""
	for part in parts:
		text += str(part) + ":"
	return text.md5_text()
