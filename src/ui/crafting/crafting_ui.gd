## Keyboard-first crafting panel. Reads the player's CraftingSystem through the
## `player_crafting` group and renders one card per recipe with live ingredient
## counts and availability.
##
## Press the `crafting` action (C) to show or hide the panel, and press 1-9 to
## craft the matching row. Mouse clicking is intentionally not required because
## the mouse is captured during play. See docs/CRAFTING.md.
class_name CraftingUI
extends Control

@export var toggle_action: StringName = &"crafting"
## Start shown so the current build can be tested immediately.
@export var start_visible: bool = true

var crafting: CraftingSystem
var _recipes: Array = []
var _row_texts: Array[String] = []

@onready var _panel: PanelContainer = $Panel
@onready var _list: VBoxContainer = $Panel/Margin/VBox/Scroll/List
@onready var _title: Label = $Panel/Margin/VBox/Header/Title
@onready var _count: Label = $Panel/Margin/VBox/Header/Count
@onready var _hint: Label = $Panel/Margin/VBox/Hint
@onready var _status: Label = $Panel/Margin/VBox/Status


func _ready() -> void:
	visible = start_visible
	_panel.add_theme_stylebox_override("panel", UITheme.panel_style())
	UITheme.apply_title(_title)
	UITheme.apply_small(_count)
	UITheme.apply_status(_status)
	UITheme.apply_small(_hint)
	_list.add_theme_constant_override("separation", 8)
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
	return _row_texts.duplicate()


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
	_row_texts.clear()
	for i in _recipes.size():
		_list.add_child(_make_card(i, _recipes[i]))
	_count.text = "%d RECIPES" % _recipes.size()


func _make_card(index: int, recipe: CraftingRecipe) -> Control:
	var reason := crafting.get_validation_reason(recipe)
	var ready := reason == &""

	var card := PanelContainer.new()
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_theme_stylebox_override("panel", UITheme.card_style(ready))

	var margin := MarginContainer.new()
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", 9)
	margin.add_theme_constant_override("margin_top", 8)
	margin.add_theme_constant_override("margin_right", 9)
	margin.add_theme_constant_override("margin_bottom", 8)
	card.add_child(margin)

	var label := RichTextLabel.new()
	label.bbcode_enabled = true
	label.fit_content = true
	label.scroll_active = false
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("normal_font_size", 11)
	label.add_theme_font_size_override("bold_font_size", 11)
	label.add_theme_color_override("default_color", UITheme.TEXT)
	label.text = _card_bbcode(index, recipe, reason)
	margin.add_child(label)

	_row_texts.append("%d %s x%d\n%s\n%s" % [
		index + 1,
		recipe.display_name,
		recipe.output_quantity,
		_ingredient_plain(recipe),
		_status_text(reason),
	])
	return card


func _card_bbcode(index: int, recipe: CraftingRecipe, reason: StringName) -> String:
	var chip := "[bgcolor=#4a3a1e][color=#f5c76a][b] %d [/b][/color][/bgcolor]" % (index + 1)
	var header := "%s  [color=#f5c76a][b]%s[/b][/color]  [color=#8d7d60]x%d[/color]" % [
		chip,
		recipe.display_name,
		recipe.output_quantity,
	]
	var status := "[color=#%s]%s[/color]" % [
		_status_color(reason).to_html(false),
		_status_text(reason),
	]
	return "%s\n%s\n%s" % [header, _ingredient_bbcode(recipe), status]


func _ingredient_bbcode(recipe: CraftingRecipe) -> String:
	var parts: Array[String] = []
	for entry in recipe.ingredients:
		var ingredient := entry as RecipeIngredient
		if ingredient == null:
			continue
		var have := 0
		if crafting != null and crafting.inventory != null:
			have = crafting.inventory.get_item_count(ingredient.item_id)
		var color := UITheme.AMBER if have >= ingredient.quantity else UITheme.DANGER
		parts.append("[color=#b9ad96]%s[/color] [color=#%s]%d/%d[/color]" % [
			_item_name(ingredient.item_id),
			color.to_html(false),
			have,
			ingredient.quantity,
		])
	return "   ".join(parts)


func _ingredient_plain(recipe: CraftingRecipe) -> String:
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
	return "   ".join(parts)


func _status_text(reason: StringName) -> String:
	match reason:
		&"":
			return "READY"
		&"missing_ingredients":
			return "MISSING INGREDIENTS"
		&"no_space":
			return "INVENTORY FULL"
		&"locked":
			return "LOCKED"
		&"station":
			return "REQUIRES STATION"
		_:
			return "UNAVAILABLE"


func _status_color(reason: StringName) -> Color:
	match reason:
		&"":
			return UITheme.AMBER
		&"missing_ingredients", &"no_space":
			return UITheme.DANGER
		_:
			return UITheme.TEXT_DIM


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
	_status.text = "CRAFTED %s x%d" % [_recipe_name(recipe_id).to_upper(), quantity]
	_status.add_theme_color_override("font_color", UITheme.AMBER)
	_refresh()


func _on_failed(recipe_id: StringName, reason: StringName) -> void:
	_status.text = "CANNOT CRAFT %s: %s" % [_recipe_name(recipe_id).to_upper(), reason]
	_status.add_theme_color_override("font_color", UITheme.DANGER)
	_refresh()


func _recipe_name(recipe_id: StringName) -> String:
	var recipe := crafting.get_recipe(recipe_id) if crafting != null else null
	return recipe.display_name if recipe != null else String(recipe_id)
