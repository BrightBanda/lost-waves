## Resolves stable recipe ids to CraftingRecipe resources. Authored as a
## resource so recipes can be swapped per save or test.
class_name RecipeDatabase
extends Resource

## CraftingRecipe resources. Plain Array for easy .tres authoring.
@export var recipes: Array = []


func get_recipe(id: StringName) -> CraftingRecipe:
	for entry in recipes:
		var recipe := entry as CraftingRecipe
		if recipe != null and recipe.recipe_id == id:
			return recipe
	return null


func get_recipes() -> Array:
	return recipes


## True when every recipe has a unique, non-empty id and is valid.
func is_valid() -> bool:
	var seen := {}
	for entry in recipes:
		var recipe := entry as CraftingRecipe
		if recipe == null or not recipe.is_valid():
			return false
		if seen.has(recipe.recipe_id):
			return false
		seen[recipe.recipe_id] = true
	return true
