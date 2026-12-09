## One ingredient line in a crafting recipe. Static data only.
class_name RecipeIngredient
extends Resource

## Stable item id, resolved through the inventory's ItemDatabase.
@export var item_id: StringName = &""
@export_range(1, 9999) var quantity: int = 1


func is_valid() -> bool:
	return item_id != &"" and quantity > 0
