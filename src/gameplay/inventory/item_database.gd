## Resolves stable item ids to definitions when loading saves or recipes.
## Authored as a resource so it can be swapped per save or test.
class_name ItemDatabase
extends Resource

## ItemDefinition resources. Kept as a plain Array so the .tres is easy to
## author by hand; get_item() casts and skips anything that is not an item.
@export var items: Array = []


## Finds an item definition by its stable id, or null when unknown.
func get_item(id: StringName) -> ItemDefinition:
	for entry in items:
		var item := entry as ItemDefinition
		if item != null and item.id == id:
			return item
	return null


## True when every definition has a unique, non-empty id.
func is_valid() -> bool:
	var seen := {}
	for entry in items:
		var item := entry as ItemDefinition
		if item == null or not item.is_valid():
			return false
		if seen.has(item.id):
			return false
		seen[item.id] = true
	return true
