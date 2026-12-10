## Deterministic layered terrain displacement sampled by surface direction.
##
## Three direction-sampled 3D noise layers combine into the final height:
## broad continental uplift/depressions, ridged mountains gated to uplifted
## regions, and fine detail. Direction sampling keeps values continuous across
## cube-face and chunk boundaries.
##
## See docs/PLANET.md.
class_name PlanetTerrainNoise
extends RefCounted

var _continental: FastNoiseLite
var _mountain: FastNoiseLite
var _detail: FastNoiseLite

var _amplitude: float
var _continental_weight: float
var _mountain_weight: float
var _detail_weight: float
var _mask_start: float
var _mask_end: float
var _weight_total: float


func _init(config: PlanetConfig) -> void:
	assert(config != null, "PlanetTerrainNoise needs a PlanetConfig.")

	_amplitude = config.terrain_amplitude
	_continental_weight = maxf(config.continental_weight, 0.0)
	_mountain_weight = maxf(config.mountain_weight, 0.0)
	_detail_weight = maxf(config.detail_weight, 0.0)
	_mask_start = config.mountain_mask_start
	_mask_end = maxf(config.mountain_mask_end, _mask_start)
	_weight_total = _continental_weight + _mountain_weight + _detail_weight

	_continental = _make_noise(
		config.world_seed,
		config.continental_frequency,
		config.continental_octaves,
		FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	)
	# Separate derived seeds stop the layers from sharing the same field.
	_mountain = _make_noise(
		config.world_seed + 101,
		config.mountain_frequency,
		config.mountain_octaves,
		FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	)
	_detail = _make_noise(
		config.world_seed + 202,
		config.detail_frequency,
		config.detail_octaves,
		FastNoiseLite.TYPE_SIMPLEX
	)


## Displacement in metres at a unit direction.
func height_at(direction: Vector3) -> float:
	if _weight_total <= 0.0:
		return 0.0
	var d := direction.normalized()
	var continental := _continental_noise(d)
	var mountain := _mountain_component(d, continental)
	var detail := _detail_noise(d)
	return (
		continental * _continental_weight
		+ mountain * _mountain_weight
		+ detail * _detail_weight
	) / _weight_total * _amplitude


## Per-layer scaled contributions in metres. Useful for tests and debugging.
## The three component values sum to `height`.
func height_components(direction: Vector3) -> Dictionary:
	if _weight_total <= 0.0:
		return {
			"continental": 0.0,
			"mountain": 0.0,
			"detail": 0.0,
			"height": 0.0,
			"ridge": 0.0,
			"mountain_mask": 0.0,
		}

	var d := direction.normalized()
	var continental := _continental_noise(d)
	var ridge := 1.0 - absf(_mountain_noise(d))
	ridge *= ridge
	var mask := smoothstep(_mask_start, _mask_end, continental)
	var mountain := ridge * mask
	var detail := _detail_noise(d)
	var scale := _amplitude / _weight_total
	var c := continental * _continental_weight * scale
	var m := mountain * _mountain_weight * scale
	var t := detail * _detail_weight * scale
	return {
		"continental": c,
		"mountain": m,
		"detail": t,
		"height": c + m + t,
		"ridge": ridge,
		"mountain_mask": mask,
	}


## Surface radius in metres at a unit direction.
func radius_at(direction: Vector3, planet_radius: float) -> float:
	return planet_radius + height_at(direction)


func _continental_noise(direction: Vector3) -> float:
	return _continental.get_noise_3d(direction.x, direction.y, direction.z)


func _mountain_noise(direction: Vector3) -> float:
	return _mountain.get_noise_3d(direction.x, direction.y, direction.z)


func _detail_noise(direction: Vector3) -> float:
	return _detail.get_noise_3d(direction.x, direction.y, direction.z)


func _mountain_component(direction: Vector3, continental: float) -> float:
	var ridge := 1.0 - absf(_mountain_noise(direction))
	ridge *= ridge
	return ridge * smoothstep(_mask_start, _mask_end, continental)


func _make_noise(
	seed_value: int,
	frequency: float,
	octaves: int,
	noise_type: FastNoiseLite.NoiseType
) -> FastNoiseLite:
	var noise := FastNoiseLite.new()
	noise.seed = seed_value
	noise.noise_type = noise_type
	noise.frequency = maxf(frequency, 0.0001)
	noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	noise.fractal_octaves = maxi(octaves, 1)
	noise.fractal_lacunarity = 2.0
	noise.fractal_gain = 0.5
	return noise
