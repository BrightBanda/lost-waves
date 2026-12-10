## Static definition of a handcrafted planet landmark.
##
## Landmarks are placed globally from a seeded stream, then streamed around the
## viewer by `PlanetContentManager`. Constraints keep them on suitable biomes
## and slopes. See docs/PLANET.md.
class_name PlanetLandmarkDefinition
extends Resource

@export var id: StringName = &""
@export var display_name: String = ""
@export_multiline var description: String = ""
## Reusable scene. Its root should be an `Interactable` for player discovery.
@export var scene: PackedScene
## Target number of this landmark across the whole planet.
@export_range(0, 64, 1) var count: int = 1
## Minimum centre-to-centre spacing from any other landmark/resource, in metres.
@export var min_spacing: float = 220.0

@export_group("Placement constraints")
@export_range(-1.0, 1.0, 0.01) var elevation_min: float = -1.0
@export_range(-1.0, 1.0, 0.01) var elevation_max: float = 1.0
@export_range(0.0, 89.0, 0.5) var max_slope_degrees: float = 25.0
## At least one tag must match the biome. Empty accepts every biome.
@export var biome_tags: PackedStringArray = PackedStringArray()


func is_valid() -> bool:
	return (
		id != &""
		and scene != null
		and count >= 0
		and min_spacing >= 0.0
		and elevation_min <= elevation_max
		and max_slope_degrees >= 0.0
		and max_slope_degrees <= 89.0
	)


func fingerprint() -> String:
	var text := ""
	for part in [
		id,
		count,
		min_spacing,
		elevation_min,
		elevation_max,
		max_slope_degrees,
		biome_tags,
		scene.resource_path if scene != null else "",
	]:
		text += str(part) + ":"
	return text.md5_text()
