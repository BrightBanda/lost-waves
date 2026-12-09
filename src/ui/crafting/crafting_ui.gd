## Keyboard-first crafting panel. Reads the player's CraftingSystem through the
## `player_crafting` group and lists every recipe with live ingredient counts.
##
## Press the `crafting` action (C) to show or hide the panel, and press 1-9 to
## craft the matching row. Mouse clicking is intentionally not required because
## the mouse is captured during play. See docs/CRAFTING.md.
class_name CraftingUI
extends Control

@export var toggle_action: StringName = &"crafting"
## Start shown so the Phase 3 loop can be tested immediately.
@export var start_visible: bool = true

var crafting: CraftingSystem
var _recipes: Array = []

@onready var _list: VBoxContainer = $Panel/Margin/VBox/List
@onready var _title: Label = $Panel/Margin/VBox/Title
@onready var _hint: Label = $Panel/Margin/VBox/Hint
@onready var _status: Label = $Panel/Margin/VBox/Status


func _ready() -> void:
	visible = start_visible
	_title.add_theme_color_override("font_color", Color(0.93, 0.72, 0.38))
	_title.add_theme_font_size_override("font_size", 16)
	_hint.add_theme_color_override("font_color", Color(0.55, 0.5, 0.42))
	_hint.add_theme_font_size_override("font_size", 11)
	_status.add_theme_color_override("font_color", Color(0.88, 0.42, 0.32))
	_status.add_theme_font_size_override("font_size", 11)
	_bind_crafting()


func _process(_delta: float) -> void:
	if crafting == null:
		_bind_crafting()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(toggle_action):
		toggle()
		get_viewport().set_input_as_handled()
		return

	if not visible:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var index := _hotkey_index(event)
		if index >= 0:
			craft_index(index)
			get_viewport().set_input_as_handled()


func toggle() -> void:
	visible = not visible


## Crafts the recipe shown in row `index`. Returns true on success.
func craft_index(index: int) -> bool:
	if crafting == null:
		return false
	_recipes = crafting.get_recipes()
	if index < 0 or index >= _recipes.size():
		return false
	return crafting.craft(_recipes[index])


## Text of each visible recipe row, in display order. Used by tests.
func get_row_texts() -> Array[String]:
	var texts: Array[String] = []
	for child in _list.get_children():
		var label := child as Label
		if label != null:
			texts.append(label.text)
	return texts


## Whether each displayed recipe can currently be crafted.
func get_craftable_states() -> Array[bool]:
	var states: Array[bool] = []
	if crafting == null:
		return states
	_recipes = crafting.get_recipes()
	for recipe in _recipes:
		states.append(crafting.can_craft(recipe))
	return states


func _bind_crafting() -> void:
	var node := get_tree().get_first_node_in_group("player_crafting")
	if node is not CraftingSystem:
		return
	crafting = node
	_recipes = crafting.get_recipes()

	if not crafting.crafting_completed.is_connected(_on_crafted):
		crafting.crafting_completed.connect(_on_crafted)
	if not crafting.crafting_failed.is_connected(_on_failed):
		crafting.crafting_failed.connect(_on_failed)
	if crafting.inventory != null and not crafting.inventory.inventory_changed.is_connected(_refresh):
		crafting.inventory.inventory_changed.connect(_refresh)

	_refresh()


func _refresh() -> void:
	if crafting == null:
		return
	for child in _list.get_children():
		_list.remove_child(child)
		child.queue_free()

	_recipes = crafting.get_recipes()
	for i in _recipes.size():
		_list.add_child(_make_row(i, _recipes[i]))


func _make_row(index: int, recipe: CraftingRecipe) -> Label:
	var label := Label.new()
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", 11)

	var prefix := "[%d] " % (index + 1) if index < 9 else "     "
	var craftable := crafting.can_craft(recipe)
	label.text = "%s%s -> x%d\n%s" % [
		prefix,
		recipe.display_name,
		recipe.output_quantity,
		_ingredient_text(recipe),
	]
	label.add_theme_color_override(
		"font_color",
		Color(0.95, 0.8, 0.5) if craftable else Color(0.6, 0.55, 0.5)
	)
	return label


func _ingredient_text(recipe: CraftingRecipe) -> String:
	var parts: Array[String] = []
	for entry in recipe.ingredients:
		var ingredient := entry as RecipeIngredient
		if ingredient == null:
			continue
		var have := 0
		if crafting != null and crafting.inventory != null:
			have = crafting.inventory.get_item_count(ingredient.item_id)
		parts.append("%s %d/%d" % [
			_item_name(ingredient.item_id),
			have,
			ingredient.quantity,
		])
	return ", ".join(parts)


func _item_name(item_id: StringName) -> String:
	if crafting != null and crafting.inventory != null and crafting.inventory.item_database != null:
		var item := crafting.inventory.item_database.get_item(item_id)
		if item != null:
			return item.display_name
	return String(item_id)


func _hotkey_index(event: InputEventKey) -> int:
	var code: int = event.physical_keycode if event.physical_keycode != 0 else event.keycode
	if code >= KEY_1 and code <= KEY_9:
		return code - KEY_1
	return -1


func _on_crafted(recipe_id: StringName, _output_id: StringName, quantity: int) -> void:
	_status.text = "Crafted %s x%d" % [_recipe_name(recipe_id), quantity]
	_refresh()


func _on_failed(recipe_id: StringName, reason: StringName) -> void:
	_status.text = "Cannot craft %s: %s" % [_recipe_name(recipe_id), reason]
	_refresh()


func _recipe_name(recipe_id: StringName) -> String:
	var recipe := crafting.get_recipe(recipe_id) if crafting != null else null
	return recipe.display_name if recipe != null else String(recipe_id)
