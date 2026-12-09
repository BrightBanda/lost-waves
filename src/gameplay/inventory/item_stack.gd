## An amount of one item type. Used inside inventory slots; save files store
## the item id and quantity, not this object.
class_name ItemStack
extends RefCounted

var definition: ItemDefinition
var quantity: int = 0


func _init(item_definition: ItemDefinition = null, amount: int = 0) -> void:
	definition = item_definition
	quantity = amount


func get_id() -> StringName:
	return definition.id if definition != null else &""


func is_empty() -> bool:
	return definition == null or quantity <= 0


func copy() -> ItemStack:
	return ItemStack.new(definition, quantity)
