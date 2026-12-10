## Deterministic terrain displacement sampled by surface direction.
##
## Direction-based 3D noise keeps values continuous across cube-face edges.
## Phase 1 uses a single fractal layer; continental, mountain and detail
## layers arrive in a later terrain phase. See docs/PLANET.md.
class_name PlanetTerrainNoise
extends RefCounted

var _noise: FastNoiseLite
var _amplitude: float


func _init(config: PlanetConfig) -> void:
	assert(config != null, "PlanetTerrainNoise needs a PlanetConfig.")
	_amplitude = config.terrain_amplitude
	_noise = FastNoiseLite.new()
	_noise.seed = config.world_seed
	_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_noise.frequency = config.noise_frequency
	_noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	_noise.fractal_octaves = config.noise_octaves
	_noise.fractal_lacunarity = 2.0
	_noise.fractal_gain = 0.5


## Displacement in metres at a unit direction.
func height_at(direction: Vector3) -> float:
	var d := direction.normalized()
	return _noise.get_noise_3d(d.x, d.y, d.z) * _amplitude


## Surface radius in metres at a unit direction.
func radius_at(direction: Vector3, planet_radius: float) -> float:
	return planet_radius + height_at(direction)
