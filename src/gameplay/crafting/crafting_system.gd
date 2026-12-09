## Validates and executes recipes against one inventory. Scene-level service,
## not an autoload: each player/crafting station can own its own system.
##
## craft() is atomic: every ingredient is checked first, output space is
## simulated after consumption, and nothing changes when validation fails.
## See docs/CRAFTING.md.
class_name CraftingSystem
extends Node

## `quantity` of `output_id` was produced and the recipe was consumed.
signal crafting_completed(recipe_id: StringName, output_id: StringName, quantity: int)
## The craft was rejected. Reasons: invalid, locked, station,
## missing_ingredients, no_space, unknown_recipe.
signal crafting_failed(recipe_id: StringName, reason: StringName)

@export var inventory: InventoryComponent
@export var recipe_database: RecipeDatabase
## Optional direct list used when no database is assigned.
@export var recipes: Array = []


func get_recipes() -> Array:
	if recipe_database != null:
		return recipe_database.get_recipes()
	return recipes


func get_recipe(recipe_id: StringName) -> CraftingRecipe:
	if recipe_database != null:
		return recipe_database.get_recipe(recipe_id)
	for entry in recipes:
		var recipe := entry as CraftingRecipe
		if recipe != null and recipe.recipe_id == recipe_id:
			return recipe
	return null


func can_craft(recipe: CraftingRecipe) -> bool:
	return get_validation_reason(recipe) == &""


## Returns an empty StringName when the craft would succeed, otherwise the
## failure reason also emitted by crafting_failed.
func get_validation_reason(recipe: CraftingRecipe) -> StringName:
	if recipe == null or inventory == null or not recipe.is_valid():
		return &"invalid"
	if not recipe.unlocked:
		return &"locked"
	if recipe.required_station != &"":
		return &"station"

	var removals: Array = []
	for entry in recipe.ingredients:
		var ingredient := entry as RecipeIngredient
		if ingredient == null or not ingredient.is_valid():
			return &"invalid"
		if not inventory.has_item(ingredient.item_id, ingredient.quantity):
			return &"missing_ingredients"
		removals.append({"id": ingredient.item_id, "quantity": ingredient.quantity})

	if not inventory.can_fit_after_removal(recipe.output_item, recipe.output_quantity, removals):
		return &"no_space"
	return &""


## Consumes ingredients and grants the output. Returns true on success.
func craft(recipe: CraftingRecipe) -> bool:
	var reason := get_validation_reason(recipe)
	if reason != &"":
		crafting_failed.emit(recipe.recipe_id, reason)
		return false

	for entry in recipe.ingredients:
		var ingredient := entry as RecipeIngredient
		inventory.remove_item(ingredient.item_id, ingredient.quantity)

	inventory.add_item(recipe.output_item, recipe.output_quantity)
	crafting_completed.emit(
		recipe.recipe_id,
		recipe.output_item.id,
		recipe.output_quantity
	)
	return true


func craft_recipe_by_id(recipe_id: StringName) -> bool:
	var recipe := get_recipe(recipe_id)
	if recipe == null:
		crafting_failed.emit(recipe_id, &"unknown_recipe")
		return false
	return craft(recipe)
