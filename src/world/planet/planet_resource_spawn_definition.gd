## Static definition of a deterministically placed resource deposit.
##
## The scene should root in `ResourceNode`. `PlanetContentManager` assigns the
## definition and a stable persistent id before adding it to the tree.
## See docs/PLANET.md.
class_name PlanetResourceSpawnDefinition
extends Resource

@export var id: StringName = &""
@export var display_name: String = ""
@export var resource: ResourceDefinition
## Reusable resource scene. It must use the `ResourceNode` script.
@export var scene: PackedScene
## Target number of this deposit across the whole planet.
@export_range(0, 512, 1) var count: int = 50
## Minimum spacing from other resource deposits and landmarks, in metres.
@export var min_spacing: float = 25.0

@export_group("Placement constraints")
@export_range(-1.0, 1.0, 0.01) var elevation_min: float = -1.0
@export_range(-1.0, 1.0, 0.01) var elevation_max: float = 1.0
@export_range(0.0, 89.0, 0.5) var max_slope_degrees: float = 35.0
## At least one tag must match the biome. Empty accepts every biome.
@export var biome_tags: PackedStringArray = PackedStringArray()
@export var scale_min: float = 0.85
@export var scale_max: float = 1.2


func is_valid() -> bool:
	return (
		id != &""
		and resource != null
		and scene != null
		and count > 0
		and min_spacing >= 0.0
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
		count,
		min_spacing,
		elevation_min,
		elevation_max,
		max_slope_degrees,
		biome_tags,
		scale_min,
		scale_max,
		resource.resource_id if resource != null else &"",
		scene.resource_path if scene != null else "",
	]:
		text += str(part) + ":"
	return text.md5_text()
