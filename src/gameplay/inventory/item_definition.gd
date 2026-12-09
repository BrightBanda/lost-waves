## Describes an item type. Static data only; never stores a player's amount.
## Create instances as .tres files under src/data/items/.
class_name ItemDefinition
extends Resource

## Stable, unique id used by saves and recipes. Never change it once shipped.
@export var id: StringName = &""
@export var display_name: String = ""
@export_multiline var description: String = ""
## Optional icon for the inventory UI.
@export var icon: Texture2D
## Maximum amount in one slot.
@export_range(1, 9999) var max_stack: int = 99
## Loose category such as "resource", "component" or "consumable".
@export var category: StringName = &"resource"
## Optional free-form tags for recipes or filtering.
@export var tags: PackedStringArray = PackedStringArray()


## True when the definition is usable by inventory and recipe systems.
func is_valid() -> bool:
	return id != &"" and max_stack > 0
