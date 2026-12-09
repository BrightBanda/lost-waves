## Describes one craftable output and the items it consumes. Create instances
## as .tres files under src/data/recipes/. See docs/CRAFTING.md.
class_name CraftingRecipe
extends Resource

## Stable id for saves and UI references.
@export var recipe_id: StringName = &""
@export var display_name: String = ""
@export_multiline var description: String = ""
## RecipeIngredient resources. Kept as a plain Array for easy .tres authoring.
@export var ingredients: Array = []
@export var output_item: ItemDefinition
@export_range(1, 9999) var output_quantity: int = 1
## Optional station id. Empty means it can be crafted anywhere.
@export var required_station: StringName = &""
## Reserved for future unlock conditions; locked recipes cannot be crafted.
@export var unlocked: bool = true


func is_valid() -> bool:
	if recipe_id == &"" or output_item == null or output_quantity <= 0:
		return false
	if ingredients.is_empty():
		return false
	for entry in ingredients:
		var ingredient := entry as RecipeIngredient
		if ingredient == null or not ingredient.is_valid():
			return false
	return true


func has_ingredient(item_id: StringName) -> bool:
	for entry in ingredients:
		var ingredient := entry as RecipeIngredient
		if ingredient != null and ingredient.item_id == item_id:
			return true
	return false
