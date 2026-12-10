## Static definition of one environmental biome.
##
## A biome is selected deterministically from normalized elevation, temperature
## and moisture. Ranges are inclusive. Higher-priority biomes win when ranges
## overlap, so a broad fallback can sit at priority 0. The spawn-rule fields are
## the stable interface later landmark, resource and decoration phases consume.
##
## See docs/PLANET.md.
class_name PlanetBiome
extends Resource

## Stable, unique id used by saves and spawn systems. Never change it once
## generated content or saves reference it.
@export var id: StringName = &""
@export var display_name: String = ""
@export_multiline var description: String = ""
## Higher values win when multiple biome ranges contain the same environment.
@export var priority: int = 0

@export_group("Environment ranges")
## Terrain height divided by `terrain_amplitude`, in [-1, 1].
@export_range(-1.0, 1.0, 0.01) var elevation_min: float = -1.0
@export_range(-1.0, 1.0, 0.01) var elevation_max: float = 1.0
@export_range(0.0, 1.0, 0.01) var temperature_min: float = 0.0
@export_range(0.0, 1.0, 0.01) var temperature_max: float = 1.0
@export_range(0.0, 1.0, 0.01) var moisture_min: float = 0.0
@export_range(0.0, 1.0, 0.01) var moisture_max: float = 1.0

@export_group("Appearance")
## Palette used by chunks where this biome is the dominant material.
@export var terrain_material: PlanetTerrainMaterial

@export_group("Spawn rules")
## Free-form tags such as "cold", "rocky" or "wet" for later placement rules.
@export var spawn_tags: PackedStringArray = PackedStringArray()
## Density multipliers consumed by later world-content phases. 1.0 is normal.
@export_range(0.0, 8.0, 0.01) var landmark_density: float = 1.0
@export_range(0.0, 8.0, 0.01) var resource_density: float = 1.0
@export_range(0.0, 8.0, 0.01) var decoration_density: float = 1.0


## True when the biome can participate in selection and spawning.
func is_valid() -> bool:
	return (
		id != &""
		and elevation_min <= elevation_max
		and temperature_min <= temperature_max
		and moisture_min <= moisture_max
	)


## True when normalized environment values fall inside this biome's ranges.
func contains(elevation: float, temperature: float, moisture: float) -> bool:
	return (
		elevation >= elevation_min
		and elevation <= elevation_max
		and temperature >= temperature_min
		and temperature <= temperature_max
		and moisture >= moisture_min
		and moisture <= moisture_max
	)


## Stable spawn-rule payload for later landmark/resource/decoration phases.
func spawn_rules() -> Dictionary:
	return {
		"biome_id": id,
		"tags": spawn_tags,
		"landmark_density": landmark_density,
		"resource_density": resource_density,
		"decoration_density": decoration_density,
	}


## Stable hash of everything that affects biome selection or spawn rules.
func fingerprint() -> String:
	var text := ""
	for part in [
		id,
		priority,
		elevation_min,
		elevation_max,
		temperature_min,
		temperature_max,
		moisture_min,
		moisture_max,
		landmark_density,
		resource_density,
		decoration_density,
		spawn_tags,
		terrain_material.fingerprint() if terrain_material != null else "none",
	]:
		text += str(part) + ":"
	return text.md5_text()
