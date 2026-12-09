## Interactable pickup that moves its items into the interactor's inventory.
## If the inventory is full, the remainder stays here: nothing is discarded.
class_name ItemPickup
extends Interactable

## Item given on interaction.
@export var item: ItemDefinition
## How many are still available here.
@export var quantity: int = 1

@onready var _label: Label3D = get_node_or_null("Label3D")


func _ready() -> void:
	_update_label()


func can_interact(interactor: Node) -> bool:
	var inventory := _find_inventory(interactor)
	return (
		item != null
		and quantity > 0
		and inventory != null
		and inventory.can_add_item(item, 1)
	)


func get_interaction_prompt(_interactor: Node) -> String:
	if item == null:
		return ""
	return "Pick up %s" % item.display_name


func interact(interactor: Node) -> void:
	var inventory := _find_inventory(interactor)
	if inventory == null or item == null or quantity <= 0:
		return

	var added := inventory.add_item(item, quantity)
	if added <= 0:
		return

	quantity -= added
	_update_label()
	super.interact(interactor)

	if quantity <= 0:
		visible = false


func _find_inventory(interactor: Node) -> InventoryComponent:
	if interactor == null:
		return null
	return interactor.get_node_or_null("InventoryComponent") as InventoryComponent


func _update_label() -> void:
	if _label == null:
		return
	if item == null or quantity <= 0:
		_label.text = ""
	else:
		_label.text = "%s x%d" % [item.display_name, quantity]
