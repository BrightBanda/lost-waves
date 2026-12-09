## Fixed-slot, stackable inventory. This is the only owner of slot contents:
## UI and pickups ask it to add or remove items, they never edit slots.
##
## Add-item order: top up matching stacks, then fill empty slots. The return
## value of add_item() is the amount actually accepted; the caller keeps the
## remainder in the world. See docs/INVENTORY.md.
class_name InventoryComponent
extends Node

## Any slot content changed (add, remove, load, clear).
signal inventory_changed
## `quantity` items with `item_id` were accepted.
signal item_added(item_id: StringName, quantity: int)
## `quantity` items with `item_id` were removed.
signal item_removed(item_id: StringName, quantity: int)
## Some of a requested add could not fit.
signal inventory_full

## Number of fixed slots.
@export_range(1, 64) var slot_count: int = 12
## Resolves ids back to definitions when loading save data.
@export var item_database: ItemDatabase

## Slots hold ItemStack instances or null. Internal; use get_slot()/get_slots().
var _slots: Array = []


func _ready() -> void:
	_ensure_slots()


## Adds up to `quantity` of `definition` and returns how many were accepted.
## Existing compatible stacks are filled first, then empty slots.
func add_item(definition: ItemDefinition, quantity: int) -> int:
	_ensure_slots()
	if definition == null or not definition.is_valid() or quantity <= 0:
		return 0

	var remaining := quantity

	for i in _slots.size():
		var stack := _slots[i] as ItemStack
		if stack == null or stack.definition == null or stack.definition.id != definition.id:
			continue
		var space: int = definition.max_stack - stack.quantity
		if space <= 0:
			continue
		var moved: int = mini(space, remaining)
		stack.quantity += moved
		remaining -= moved
		if remaining <= 0:
			break

	if remaining > 0:
		for i in _slots.size():
			if _slots[i] != null:
				continue
			var moved: int = mini(definition.max_stack, remaining)
			_slots[i] = ItemStack.new(definition, moved)
			remaining -= moved
			if remaining <= 0:
				break

	var added := quantity - remaining
	if added > 0:
		item_added.emit(definition.id, added)
		inventory_changed.emit()
	if remaining > 0:
		inventory_full.emit()
	return added


## Whether `quantity` of `definition` would fit without changing anything.
func can_add_item(definition: ItemDefinition, quantity: int) -> bool:
	_ensure_slots()
	if definition == null or not definition.is_valid() or quantity <= 0:
		return false

	var free := 0
	for slot in _slots:
		var stack := slot as ItemStack
		if stack == null:
			free += definition.max_stack
		elif stack.definition != null and stack.definition.id == definition.id:
			free += maxi(0, definition.max_stack - stack.quantity)
	return free >= quantity


## True when `definition` fits after removing each `{id, quantity}` entry in
## `removals`. Simulates the slots without changing the inventory, so crafting
## can check ingredient use and output space atomically.
func can_fit_after_removal(
	definition: ItemDefinition,
	quantity: int,
	removals: Array
) -> bool:
	_ensure_slots()
	if definition == null or not definition.is_valid() or quantity <= 0:
		return false

	var simulated: Array = []
	for slot in _slots:
		var stack := slot as ItemStack
		if stack == null:
			simulated.append(null)
		else:
			simulated.append(ItemStack.new(stack.definition, stack.quantity))

	for removal in removals:
		if typeof(removal) != TYPE_DICTIONARY:
			return false
		var item_id := StringName(str(removal.get("id", "")))
		var remaining := int(removal.get("quantity", 0))
		if item_id == &"" or remaining <= 0:
			return false
		for i in simulated.size():
			if remaining <= 0:
				break
			var stack := simulated[i] as ItemStack
			if stack == null or stack.definition == null or stack.definition.id != item_id:
				continue
			var taken: int = mini(stack.quantity, remaining)
			stack.quantity -= taken
			remaining -= taken
			if stack.quantity <= 0:
				simulated[i] = null
		if remaining > 0:
			return false

	var free := 0
	for slot in simulated:
		var stack := slot as ItemStack
		if stack == null:
			free += definition.max_stack
		elif stack.definition != null and stack.definition.id == definition.id:
			free += maxi(0, definition.max_stack - stack.quantity)
	return free >= quantity


## Removes exactly `quantity` items or changes nothing. Returns true on success.
func remove_item(item_id: StringName, quantity: int) -> bool:
	_ensure_slots()
	if quantity <= 0 or get_item_count(item_id) < quantity:
		return false

	var remaining := quantity
	for i in _slots.size():
		var stack := _slots[i] as ItemStack
		if stack == null or stack.definition == null or stack.definition.id != item_id:
			continue
		var taken: int = mini(stack.quantity, remaining)
		stack.quantity -= taken
		remaining -= taken
		if stack.quantity <= 0:
			_slots[i] = null
		if remaining <= 0:
			break

	item_removed.emit(item_id, quantity)
	inventory_changed.emit()
	return true


func has_item(item_id: StringName, quantity: int = 1) -> bool:
	return get_item_count(item_id) >= quantity


## Total amount of `item_id` across all slots.
func get_item_count(item_id: StringName) -> int:
	_ensure_slots()
	var total := 0
	for slot in _slots:
		var stack := slot as ItemStack
		if stack != null and stack.definition != null and stack.definition.id == item_id:
			total += stack.quantity
	return total


## The stack in `index`, or null. Out-of-range indexes return null.
func get_slot(index: int) -> ItemStack:
	_ensure_slots()
	if index < 0 or index >= _slots.size():
		return null
	return _slots[index] as ItemStack


## A shallow copy of the slot array, for read-only UI use.
func get_slots() -> Array:
	_ensure_slots()
	return _slots.duplicate()


func get_used_slot_count() -> int:
	_ensure_slots()
	var used := 0
	for slot in _slots:
		if slot != null:
			used += 1
	return used


## True when there are no empty slots. Partial stacks may still have room.
func is_full() -> bool:
	_ensure_slots()
	for slot in _slots:
		if slot == null:
			return false
	return true


## Empties every slot and notifies listeners.
func clear() -> void:
	_ensure_slots()
	for i in _slots.size():
		_slots[i] = null
	inventory_changed.emit()


## Saves slot contents as ids and quantities.
func get_save_data() -> Dictionary:
	_ensure_slots()
	var slots: Array = []
	for slot in _slots:
		var stack := slot as ItemStack
		if stack == null or stack.is_empty():
			slots.append({})
		else:
			slots.append({"id": String(stack.definition.id), "quantity": stack.quantity})
	return {"slot_count": slot_count, "slots": slots}


## Restores slot contents, resolving ids through item_database and skipping
## anything unknown or invalid. Safe to call with partial or malformed data.
func load_save_data(data: Dictionary) -> void:
	slot_count = clampi(int(data.get("slot_count", slot_count)), 1, 64)
	_ensure_slots(true)
	# Clear first so stale slot contents never survive a load.
	for i in _slots.size():
		_slots[i] = null

	var saved_slots: Array = data.get("slots", [])
	for i in _slots.size():
		var entry: Variant = saved_slots[i] if i < saved_slots.size() else null
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var item_id := StringName(str(entry.get("id", "")))
		var quantity := int(entry.get("quantity", 0))
		if item_id == &"" or quantity <= 0:
			continue
		var definition := _resolve_item(item_id)
		if definition == null:
			continue
		_slots[i] = ItemStack.new(definition, mini(quantity, definition.max_stack))

	inventory_changed.emit()


func _resolve_item(id: StringName) -> ItemDefinition:
	if item_database == null:
		return null
	return item_database.get_item(id)


func _ensure_slots(force: bool = false) -> void:
	slot_count = maxi(slot_count, 1)
	if not force and _slots.size() == slot_count:
		return
	_slots.resize(slot_count)


## Used by tests and tools to set a slot directly without going through the
## add rules. Gameplay code should use add_item/remove_item.
func debug_set_slot(index: int, stack: ItemStack) -> void:
	_ensure_slots()
	if index < 0 or index >= _slots.size():
		return
	_slots[index] = stack
	inventory_changed.emit()
