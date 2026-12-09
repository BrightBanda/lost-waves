## Headless integration test: aim at a pickup, interact, and check the item
## moves into the inventory and appears in the inventory UI.
##   godot --headless --path . res://tools/pickup_test.tscn
## Exits non-zero on any failed check.
extends Node

const LEVEL := "res://src/levels/test_world.tscn"
const SETTLE_FRAMES := 12

var _level: Node3D
var _player: Player
var _scrap: ItemPickup
var _copper: ItemPickup
var _ui: InventoryUI
var _stage: int = 0
var _wait: int = SETTLE_FRAMES
var _failures: Array[String] = []


func _ready() -> void:
	_level = (load(LEVEL) as PackedScene).instantiate() as Node3D
	add_child(_level)

	_player = _level.get_node_or_null("Player") as Player
	_scrap = _level.get_node_or_null("ScrapPickup") as ItemPickup
	_copper = _level.get_node_or_null("CopperPickup") as ItemPickup
	_ui = _level.get_node_or_null("InventoryUI") as InventoryUI
	if _player == null or _scrap == null or _copper == null or _ui == null:
		_fail("test world is missing the Player, pickups or InventoryUI")
		_finish()


func _physics_process(_delta: float) -> void:
	if _player == null:
		return
	if _wait > 0:
		_wait -= 1
		return

	match _stage:
		0:
			_stage_ui_ready()
		1:
			_stage_pick_scrap()
		2:
			_stage_pick_copper()
		3:
			_stage_ui_contents()
		4:
			_stage_toggle()


func _stage_ui_ready() -> void:
	_check(_ui.visible, "inventory UI starts visible")
	_check(_ui.inventory == _player.inventory, "UI is bound to the player inventory")
	_check(_ui.get_displayed_item_names().is_empty(), "UI starts with no items")
	_check(_player.inventory.get_used_slot_count() == 0, "inventory starts empty")
	_player.rotation.y = -PI / 2.0
	_next()


func _stage_pick_scrap() -> void:
	_check(_player.interaction.focused == _scrap, "facing the scrap pickup focuses it")
	_check(_player.interaction.try_interact(), "interacting with the scrap pickup succeeds")
	_check(_player.inventory.get_item_count(&"scrap_metal") == 3, "scrap enters the inventory")
	_check(_scrap.quantity == 0 and not _scrap.visible, "the emptied pickup is hidden")
	_player.rotation.y = PI / 2.0
	_next()


func _stage_pick_copper() -> void:
	_check(_player.interaction.focused == _copper, "facing the copper pickup focuses it")
	_check(_player.interaction.try_interact(), "interacting with the copper pickup succeeds")
	_check(_player.inventory.get_item_count(&"copper_wire") == 2, "copper enters the inventory")
	_next()


func _stage_ui_contents() -> void:
	var names := _ui.get_displayed_item_names()
	_check(names.has("Scrap Metal"), "UI shows the scrap stack")
	_check(names.has("Copper Wire"), "UI shows the copper stack")
	_check(_player.inventory.get_used_slot_count() == 2, "the inventory uses two slots")
	_next()


func _stage_toggle() -> void:
	var was := _ui.visible
	_ui.toggle()
	_check(_ui.visible != was, "toggle hides the UI")
	_ui.toggle()
	_check(_ui.visible == was, "toggle shows the UI again")
	_finish()


func _next() -> void:
	_stage += 1
	_wait = SETTLE_FRAMES


func _check(condition: bool, label: String) -> void:
	print("  ", "ok   " if condition else "FAIL ", label)
	if not condition:
		_failures.append(label)


func _fail(label: String) -> void:
	_failures.append(label)


func _finish() -> void:
	if _failures.is_empty():
		print("PICKUP TEST PASSED")
		get_tree().quit(0)
	else:
		for failure in _failures:
			printerr("PICKUP TEST FAILED: ", failure)
		get_tree().quit(1)
