## Describes a harvestable world resource. Static data only; create instances
## as .tres files under src/data/resources/.
class_name ResourceDefinition
extends Resource

## Stable id for saves.
@export var resource_id: StringName = &""
@export var display_name: String = ""
## Item granted per successful collection.
@export var item: ItemDefinition
## Amount granted each time collection succeeds.
@export_range(1, 99) var yield_per_collection: int = 1
## Total amount available before the node is depleted.
@export_range(1, 9999) var max_quantity: int = 10
## Cooldown between collections, in seconds.
@export var collection_duration: float = 0.0
## Optional equipment tool id needed to collect. Empty means no requirement.
@export var required_tool: StringName = &""
## Seconds before a depleted node refills. Zero disables respawning.
@export var respawn_time: float = 0.0


func is_valid() -> bool:
	return (
		resource_id != &""
		and item != null
		and yield_per_collection > 0
		and max_quantity > 0
	)
