## Deterministic environmental fields and biome selection for the planet.
##
## Elevation comes from the terrain height, temperature from latitude and
## altitude with 3D noise variation, and moisture from a second 3D noise field.
## Everything is sampled by surface direction, so environmental regions and
## biome assignment are continuous across cube faces and stable across chunk
## unload/reload. See docs/PLANET.md.
class_name PlanetBiomeMap
extends RefCounted

var config: PlanetConfig
var biome_set: PlanetBiomeSet

var _terrain_noise: PlanetTerrainNoise
var _temperature_noise: FastNoiseLite
var _moisture_noise: FastNoiseLite
var _sorted_biomes: Array[PlanetBiome] = []
var _fallback: PlanetBiome


func _init(
	value: PlanetConfig,
	biomes: PlanetBiomeSet = null,
	terrain_noise: PlanetTerrainNoise = null
) -> void:
	assert(value != null, "PlanetBiomeMap needs a PlanetConfig.")
	config = value
	biome_set = biomes
	_terrain_noise = (
		terrain_noise
		if terrain_noise != null
		else PlanetTerrainNoise.new(config)
	)
	_temperature_noise = _make_noise(
		config.world_seed + 303,
		config.temperature_frequency,
		config.temperature_octaves
	)
	_moisture_noise = _make_noise(
		config.world_seed + 404,
		config.moisture_frequency,
		config.moisture_octaves
	)

	if biome_set != null and biome_set.is_valid():
		_sorted_biomes = biome_set.sorted_biomes()
		_fallback = biome_set.get_fallback()


func has_biomes() -> bool:
	return not _sorted_biomes.is_empty() and _fallback != null


## Samples height, normalized elevation, temperature, moisture and biome.
func sample(direction: Vector3) -> Dictionary:
	var d := direction.normalized()
	var height := _terrain_noise.height_at(d)
	var amplitude := maxf(config.terrain_amplitude, 0.001)
	var elevation := clampf(height / amplitude, -1.0, 1.0)
	var latitude := absf(d.y)
	var altitude := maxf(height, 0.0) / amplitude
	var temperature := clampf(
		(
			1.0
			- latitude * config.latitude_temperature_falloff
			+ _temperature_noise.get_noise_3d(d.x, d.y, d.z)
			* config.temperature_noise_strength
			- altitude * config.altitude_temperature_falloff
		),
		0.0,
		1.0
	)
	var moisture := clampf(
		(
			0.5
			+ _moisture_noise.get_noise_3d(d.x, d.y, d.z)
			* config.moisture_noise_strength
		),
		0.0,
		1.0
	)
	var biome := _select_biome(elevation, temperature, moisture)
	return {
		"direction": d,
		"height": height,
		"elevation": elevation,
		"temperature": temperature,
		"moisture": moisture,
		"biome": biome,
		"biome_id": biome.id if biome != null else &"",
	}


## Selected biome at a direction, or null when no biome set is assigned.
func biome_at(direction: Vector3) -> PlanetBiome:
	return sample(direction)["biome"] as PlanetBiome


## Stable spawn-rule payload for the biome at a direction. Empty without biomes.
func spawn_rules_at(direction: Vector3) -> Dictionary:
	var biome := biome_at(direction)
	return biome.spawn_rules() if biome != null else {}


func _select_biome(
	elevation: float,
	temperature: float,
	moisture: float
) -> PlanetBiome:
	for biome in _sorted_biomes:
		if biome.contains(elevation, temperature, moisture):
			return biome
	return _fallback


func _make_noise(
	seed_value: int,
	frequency: float,
	octaves: int
) -> FastNoiseLite:
	var noise := FastNoiseLite.new()
	noise.seed = seed_value
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = maxf(frequency, 0.0001)
	noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	noise.fractal_octaves = maxi(octaves, 1)
	noise.fractal_lacunarity = 2.0
	noise.fractal_gain = 0.5
	return noise
