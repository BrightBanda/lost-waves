## Static definition of a biome-driven environmental decoration.
##
## Decorations are scattered per loaded chunk, not generated globally. Their
## weight is multiplied by the biome's `decoration_density`, so richer biomes
## receive more rocks, crystals, vegetation and debris. See docs/PLANET.md.
class_name PlanetDecorDefinition
extends Resource

@export var id: StringName = &""
@export var scene: PackedScene
@export_range(0.0, 20.0, 0.01) var weight: float = 1.0

@export_group("Placement constraints")
@export_range(-1.0, 1.0, 0.01) var elevation_min: float = -1.0
@export_range(-1.0, 1.0, 0.01) var elevation_max: float = 1.0
@export_range(0.0, 89.0, 0.5) var max_slope_degrees: float = 45.0
## At least one tag must match the biome. Empty accepts every biome.
@export var biome_tags: PackedStringArray = PackedStringArray()
@export var scale_min: float = 0.65
@export var scale_max: float = 1.35


func is_valid() -> bool:
	return (
		id != &""
		and scene != null
		and weight > 0.0
		and elevation_min <= elevation_max
		and max_slope_degrees >= 0.0
		and max_slope_degrees <= 89.0
		and scale_min > 0.0
		and scale_min <= scale_max
	)


func fingerprint() -> String:
	var text := ""
	for part in [
		id,
		weight,
		elevation_min,
		elevation_max,
		max_slope_degrees,
		biome_tags,
		scale_min,
		scale_max,
		scene.resource_path if scene != null else "",
	]:
		text += str(part) + ":"
	return text.md5_text()
