## Headless crafting test: validates the CraftingSystem against a standalone
## inventory, then checks the player's crafting system and UI in the test world.
##   godot --headless --path . res://tools/crafting_test.tscn
## Exits non-zero on any failed check.
extends Node

const LEVEL := "res://src/levels/test_world.tscn"
const ITEM_DB := preload("res://src/data/item_database.tres")
const RECIPE_DB := preload("res://src/data/recipe_database.tres")
const SETTLE_FRAMES := 20

var _level: Node3D
var _player: Player
var _ui: CraftingUI
var _stage: int = 0
var _wait: int = SETTLE_FRAMES
var _failures: Array[String] = []

var _model_inventory: InventoryComponent
var _model_crafting: CraftingSystem
var _fuse: CraftingRecipe
var _completed: int = 0
var _failed: int = 0


func _ready() -> void:
	_fuse = RECIPE_DB.get_recipe(&"signal_fuse")
	if _fuse == null:
		_fail("signal_fuse recipe is missing from the database")
		_finish()
		return

	_model_inventory = InventoryComponent.new()
	_model_inventory.slot_count = 4
	_model_inventory.item_database = ITEM_DB
	add_child(_model_inventory)

	_model_crafting = CraftingSystem.new()
	_model_crafting.inventory = _model_inventory
	_model_crafting.recipe_database = RECIPE_DB
	add_child(_model_crafting)
	_model_crafting.crafting_completed.connect(_on_crafted)
	_model_crafting.crafting_failed.connect(_on_failed)

	_run_model_tests()

	_level = (load(LEVEL) as PackedScene).instantiate() as Node3D
	add_child(_level)
	_player = _level.get_node_or_null("Player") as Player
	_ui = _level.get_node_or_null("CraftingUI") as CraftingUI
	if _player == null or _ui == null:
		_fail("test world is missing the Player or CraftingUI")
		_finish()


func _run_model_tests() -> void:
	var scrap := ITEM_DB.get_item(&"scrap_metal")
	var copper := ITEM_DB.get_item(&"copper_wire")
	var fuse := ITEM_DB.get_item(&"signal_fuse")

	# Empty inventory: rejected without changing anything.
	_check(not _model_crafting.can_craft(_fuse), "recipe is not craftable when empty")
	_check(not _model_crafting.craft(_fuse), "crafting fails when empty")
	_check(_failed == 1, "crafting_failed fired for the empty attempt")
	_check(_model_inventory.get_used_slot_count() == 0, "the failed craft changed no slots")

	# Successful craft consumes inputs and grants the output.
	_model_inventory.add_item(scrap, 3)
	_model_inventory.add_item(copper, 2)
	_check(_model_crafting.can_craft(_fuse), "recipe is craftable with the right ingredients")
	_check(_model_crafting.craft(_fuse), "crafting succeeds")
	_check(_completed == 1, "crafting_completed fired once")
	_check(_model_inventory.get_item_count(&"scrap_metal") == 0, "scrap is consumed")
	_check(_model_inventory.get_item_count(&"copper_wire") == 0, "copper is consumed")
	_check(_model_inventory.get_item_count(&"signal_fuse") == 1, "the fuse is added")

	# Insufficient ingredients: rejected atomically.
	_model_inventory.clear()
	_model_inventory.add_item(scrap, 2)
	_model_inventory.add_item(copper, 2)
	var failed_before := _failed
	_check(not _model_crafting.craft(_fuse), "crafting fails with too little scrap")
	_check(_failed == failed_before + 1, "failure was reported")
	_check(_model_inventory.get_item_count(&"scrap_metal") == 2, "scrap is untouched on failure")
	_check(_model_inventory.get_item_count(&"copper_wire") == 2, "copper is untouched on failure")
	_check(_model_inventory.get_item_count(&"signal_fuse") == 0, "no output is granted on failure")

	# Output capacity is checked after ingredients are consumed.
	_model_inventory.clear()
	_model_inventory.slot_count = 2
	_model_inventory.add_item(scrap, 3)
	_model_inventory.add_item(copper, 2)
	var big := CraftingRecipe.new()
	big.recipe_id = &"big_test"
	big.display_name = "Big Test"
	big.ingredients = [_ingredient(&"scrap_metal", 3)]
	big.output_item = fuse
	big.output_quantity = 11
	_check(not _model_crafting.can_craft(big), "an output that cannot fit is rejected")
	_check(not _model_crafting.craft(big), "crafting fails when the output cannot fit")
	_check(_model_inventory.get_item_count(&"scrap_metal") == 3, "no inputs are lost on no-space")
	_check(_model_inventory.get_item_count(&"signal_fuse") == 0, "no partial output is added")


func _physics_process(_delta: float) -> void:
	if _player == null or _ui == null:
		return
	if _wait > 0:
		_wait -= 1
		return

	match _stage:
		0:
			_stage_ui_ready()
		1:
			_stage_craft_from_ui()
		2:
			_stage_toggle()


func _stage_ui_ready() -> void:
	_check(_ui.visible, "crafting UI starts visible")
	_check(_ui.crafting == _player.crafting, "UI is bound to the player crafting system")
	_check(_player.crafting.get_recipes().size() == 2, "both recipes are loaded")
	_check(_ui.get_row_texts().size() == 2, "UI lists both recipes")
	_check(_ui.get_row_texts()[0].contains("Signal Fuse"), "first row is the signal fuse")
	_check(not _ui.get_craftable_states()[0], "the fuse starts uncraftable")
	_check(not _player.crafting.can_craft(_fuse), "the player system agrees")

	_player.inventory.add_item(ITEM_DB.get_item(&"scrap_metal"), 3)
	_player.inventory.add_item(ITEM_DB.get_item(&"copper_wire"), 2)
	_next()


func _stage_craft_from_ui() -> void:
	_check(_ui.get_craftable_states()[0], "the UI sees the fuse as craftable")
	_check(_ui.craft_index(0), "crafting from the first UI row succeeds")
	_check(_player.inventory.get_item_count(&"signal_fuse") == 1, "the fuse enters the player inventory")
	_check(_player.inventory.get_item_count(&"scrap_metal") == 0, "UI craft consumed the scrap")
	_check(_player.inventory.get_item_count(&"copper_wire") == 0, "UI craft consumed the copper")
	_check(not _ui.get_craftable_states()[0], "the row is no longer craftable")
	_next()


func _stage_toggle() -> void:
	var was := _ui.visible
	_ui.toggle()
	_check(_ui.visible != was, "toggle hides the crafting UI")
	_ui.toggle()
	_check(_ui.visible == was, "toggle shows the crafting UI again")
	_finish()


func _ingredient(item_id: StringName, quantity: int) -> RecipeIngredient:
	var ingredient := RecipeIngredient.new()
	ingredient.item_id = item_id
	ingredient.quantity = quantity
	return ingredient


func _next() -> void:
	_stage += 1
	_wait = SETTLE_FRAMES


func _on_crafted(_recipe_id: StringName, _output_id: StringName, _quantity: int) -> void:
	_completed += 1


func _on_failed(_recipe_id: StringName, _reason: StringName) -> void:
	_failed += 1


func _check(condition: bool, label: String) -> void:
	print("  ", "ok   " if condition else "FAIL ", label)
	if not condition:
		_failures.append(label)


func _fail(label: String) -> void:
	_failures.append(label)


func _finish() -> void:
	if _failures.is_empty():
		print("CRAFTING TEST PASSED")
		get_tree().quit(0)
	else:
		for failure in _failures:
			printerr("CRAFTING TEST FAILED: ", failure)
		get_tree().quit(1)
