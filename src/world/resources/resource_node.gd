## Harvestable world object. The player interacts, the node validates its own
## state and tool requirement, then asks the interactor's inventory to accept
## the yield. Whatever does not fit stays in the node. See docs/RESOURCES.md.
class_name ResourceNode
extends Interactable

## Emitted after a successful collection.
signal collected(amount: int, remaining: int)
## Emitted when the node runs out.
signal depleted

@export var definition: ResourceDefinition
## Remaining amount. Negative means "use definition.max_quantity".
@export var available_quantity: int = -1
## Stable id for future save/restore.
@export var persistent_id: StringName = &""

var _cooldown: float = 0.0
var _respawn_left: float = 0.0

@onready var _label: Label3D = get_node_or_null("Label3D")


func _ready() -> void:
	if available_quantity < 0 and definition != null:
		available_quantity = definition.max_quantity
	_update_label()


func _process(delta: float) -> void:
	if _cooldown > 0.0:
		_cooldown = maxf(_cooldown - delta, 0.0)

	if _respawn_left > 0.0:
		_respawn_left = maxf(_respawn_left - delta, 0.0)
		if _respawn_left <= 0.0:
			_respawn()


func can_interact(interactor: Node) -> bool:
	if definition == null or available_quantity <= 0 or _cooldown > 0.0:
		return false
	if not _has_required_tool(interactor):
		return false
	var inventory := _find_inventory(interactor)
	return inventory != null and inventory.can_add_item(definition.item, 1)


func get_interaction_prompt(interactor: Node) -> String:
	if definition == null or available_quantity <= 0 or _cooldown > 0.0:
		return ""
	var inventory := _find_inventory(interactor)
	if inventory != null and not inventory.can_add_item(definition.item, 1):
		return "Inventory full"
	return "Collect %s" % definition.display_name


func interact(interactor: Node) -> void:
	var inventory := _find_inventory(interactor)
	if inventory == null or definition == null or available_quantity <= 0 or _cooldown > 0.0:
		return

	var amount: int = mini(definition.yield_per_collection, available_quantity)
	var added := inventory.add_item(definition.item, amount)
	if added <= 0:
		return

	available_quantity -= added
	_cooldown = definition.collection_duration
	collected.emit(added, available_quantity)
	_update_label()
	super.interact(interactor)

	if available_quantity <= 0:
		visible = false
		depleted.emit()
		if definition.respawn_time > 0.0:
			_respawn_left = definition.respawn_time


func _respawn() -> void:
	if definition == null:
		return
	available_quantity = definition.max_quantity
	visible = true
	_update_label()


func _find_inventory(interactor: Node) -> InventoryComponent:
	if interactor == null:
		return null
	return interactor.get_node_or_null("InventoryComponent") as InventoryComponent


func _has_required_tool(interactor: Node) -> bool:
	if definition == null or definition.required_tool == &"":
		return true
	var equipment := interactor.get_node_or_null("EquipmentComponent")
	if equipment == null or not equipment.has_method("has_equipped_tool"):
		return false
	return equipment.has_equipped_tool(definition.required_tool)


func _update_label() -> void:
	if _label == null:
		return
	if definition == null or available_quantity <= 0:
		_label.text = ""
	else:
		_label.text = "%s x%d" % [definition.display_name, available_quantity]
