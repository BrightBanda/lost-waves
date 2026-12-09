## Headless unit tests for the fixed-slot inventory model.
##   godot --headless --path . res://tools/inventory_test.tscn
## Covers empty state, stacking, splitting, full inventory, atomic removal,
## queries and save/load. Exits non-zero on any failed check.
extends Node

const SLOT_COUNT := 4
const MAX_STACK := 10

var _failures: Array[String] = []
var _inventory: InventoryComponent
var _scrap: ItemDefinition
var _wire: ItemDefinition
var _added_events: int = 0
var _removed_events: int = 0
var _full_events: int = 0


func _ready() -> void:
	_scrap = _make_item(&"scrap", "Scrap", MAX_STACK)
	_wire = _make_item(&"wire", "Wire", MAX_STACK)

	_inventory = InventoryComponent.new()
	_inventory.slot_count = SLOT_COUNT
	add_child(_inventory)
	_inventory.item_added.connect(func(_id: StringName, _q: int) -> void: _added_events += 1)
	_inventory.item_removed.connect(func(_id: StringName, _q: int) -> void: _removed_events += 1)
	_inventory.inventory_full.connect(func() -> void: _full_events += 1)

	_test_empty_and_add()
	_test_stacking()
	_test_split_across_slots()
	_test_full_inventory()
	_test_remove()
	_test_has_item()
	_test_save_and_load()
	_test_unknown_save_entries()
	_finish()


func _test_empty_and_add() -> void:
	_fresh()
	_check(_inventory.get_item_count(_scrap.id) == 0, "a fresh inventory is empty")

	var added := _inventory.add_item(_scrap, 5)
	_check(added == 5, "add_item() returns the amount accepted")
	_check(_inventory.get_item_count(_scrap.id) == 5, "the item is counted in the inventory")
	_check(_inventory.get_used_slot_count() == 1, "a single stack uses one slot")
	var slot := _inventory.get_slot(0)
	_check(
		slot != null and slot.definition.id == _scrap.id and slot.quantity == 5,
		"the stack holds the item and amount"
	)
	_check(_added_events == 1, "item_added was emitted once")


func _test_stacking() -> void:
	_fresh()
	_inventory.add_item(_scrap, 5)
	_inventory.add_item(_scrap, 3)
	_check(_inventory.get_item_count(_scrap.id) == 8, "stacking adds to the count")
	_check(_inventory.get_used_slot_count() == 1, "stacking does not use a new slot")
	_check(_inventory.get_slot(1) == null, "the second slot stays empty")


func _test_split_across_slots() -> void:
	_fresh()
	var added := _inventory.add_item(_scrap, 15)
	var slot_zero := _inventory.get_slot(0)
	var slot_one := _inventory.get_slot(1)
	_check(added == 15, "the whole request is accepted across slots")
	_check(_inventory.get_item_count(_scrap.id) == 15, "the split amount is counted")
	_check(_inventory.get_used_slot_count() == 2, "the split uses two slots")
	_check(
		slot_zero != null and slot_zero.quantity == MAX_STACK,
		"the first slot fills to max_stack"
	)
	_check(slot_one != null and slot_one.quantity == 5, "the rest goes into the second slot")


func _test_full_inventory() -> void:
	_fresh()
	var added := _inventory.add_item(_scrap, SLOT_COUNT * MAX_STACK + 5)
	_check(added == SLOT_COUNT * MAX_STACK, "a full inventory accepts only its capacity")
	_check(_inventory.get_item_count(_scrap.id) == SLOT_COUNT * MAX_STACK, "capacity is reached")
	_check(_inventory.get_used_slot_count() == SLOT_COUNT, "every slot is used")
	_check(_full_events == 1, "inventory_full was emitted")
	_check(not _inventory.can_add_item(_scrap, 1), "can_add_item() rejects when full")


func _test_remove() -> void:
	_fresh()
	_inventory.add_item(_scrap, 25)
	_check(_inventory.remove_item(_scrap.id, 15), "removing an available amount succeeds")
	_check(_inventory.get_item_count(_scrap.id) == 10, "the removed amount is subtracted")
	_check(_removed_events == 1, "item_removed was emitted once")

	var before := _inventory.get_item_count(_scrap.id)
	_check(not _inventory.remove_item(_scrap.id, 11), "removing too much fails")
	_check(_inventory.get_item_count(_scrap.id) == before, "a failed removal changes nothing")

	_check(_inventory.remove_item(_scrap.id, 10), "removing the exact amount succeeds")
	_check(_inventory.get_item_count(_scrap.id) == 0, "the inventory empties")
	_check(_inventory.get_used_slot_count() == 0, "the slots are freed")


func _test_has_item() -> void:
	_fresh()
	_inventory.add_item(_scrap, 7)
	_check(_inventory.has_item(_scrap.id, 7), "has_item() accepts an exact amount")
	_check(not _inventory.has_item(_scrap.id, 8), "has_item() rejects a larger amount")
	_check(_inventory.has_item(_scrap.id), "has_item() defaults to one")


func _test_save_and_load() -> void:
	_fresh()
	_inventory.add_item(_scrap, 5)
	_inventory.add_item(_wire, 3)
	var data := _inventory.get_save_data()

	var restored := InventoryComponent.new()
	restored.slot_count = SLOT_COUNT
	restored.item_database = _make_database([_scrap, _wire])
	add_child(restored)
	restored.load_save_data(data)

	_check(restored.get_item_count(_scrap.id) == 5, "saved scrap quantity restores")
	_check(restored.get_item_count(_wire.id) == 3, "saved wire quantity restores")
	var slot_zero := restored.get_slot(0)
	var slot_one := restored.get_slot(1)
	_check(slot_zero != null and slot_zero.definition.id == _scrap.id, "slot 0 restores scrap")
	_check(slot_one != null and slot_one.definition.id == _wire.id, "slot 1 restores wire")
	restored.free()


func _test_unknown_save_entries() -> void:
	_fresh()
	_inventory.item_database = _make_database([_scrap, _wire])
	var data := {
		"slot_count": SLOT_COUNT,
		"slots": [
			{"id": "does_not_exist", "quantity": 4},
			{"id": "scrap", "quantity": -2},
			"not a dictionary",
			{},
		],
	}
	_inventory.load_save_data(data)
	_check(_inventory.get_item_count(&"does_not_exist") == 0, "unknown ids are skipped")
	_check(_inventory.get_item_count(_scrap.id) == 0, "invalid quantities are skipped")
	_check(_inventory.get_used_slot_count() == 0, "malformed save entries leave slots empty")


func _fresh() -> void:
	_inventory.clear()
	_added_events = 0
	_removed_events = 0
	_full_events = 0


func _make_item(id: StringName, display: String, max_stack: int) -> ItemDefinition:
	var item := ItemDefinition.new()
	item.id = id
	item.display_name = display
	item.max_stack = max_stack
	return item


func _make_database(items: Array) -> ItemDatabase:
	var database := ItemDatabase.new()
	database.items = items
	return database


func _check(condition: bool, label: String) -> void:
	print("  ", "ok   " if condition else "FAIL ", label)
	if not condition:
		_failures.append(label)


func _finish() -> void:
	if _failures.is_empty():
		print("INVENTORY TEST PASSED")
		get_tree().quit(0)
	else:
		for failure in _failures:
			printerr("INVENTORY TEST FAILED: ", failure)
		get_tree().quit(1)
