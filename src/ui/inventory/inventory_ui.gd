## Inventory panel. Reads an InventoryComponent through the `player_inventory`
## group and renders its fixed slots. Never edits slots.
##
## Press the `inventory` action (I) to show or hide it. See docs/INVENTORY.md.
class_name InventoryUI
extends Control

const SLOT_MIN_SIZE := Vector2(78, 64)

@export var toggle_action: StringName = &"inventory"
## Start shown so the current build can be tested immediately.
@export var start_visible: bool = true

var inventory: InventoryComponent

@onready var _panel: PanelContainer = $Panel
@onready var _grid: GridContainer = $Panel/Margin/VBox/Grid
@onready var _title: Label = $Panel/Margin/VBox/Header/Title
@onready var _count: Label = $Panel/Margin/VBox/Header/Count
@onready var _status: Label = $Panel/Margin/VBox/Status
@onready var _hint: Label = $Panel/Margin/VBox/Hint


func _ready() -> void:
	visible = start_visible
	_panel.add_theme_stylebox_override("panel", UITheme.panel_style())
	UITheme.apply_title(_title)
	UITheme.apply_small(_count)
	UITheme.apply_status(_status)
	UITheme.apply_small(_hint)
	_grid.add_theme_constant_override("h_separation", 6)
	_grid.add_theme_constant_override("v_separation", 6)
	_bind_inventory()


func _process(_delta: float) -> void:
	if inventory == null:
		_bind_inventory()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(toggle_action):
		toggle()
		get_viewport().set_input_as_handled()


func toggle() -> void:
	visible = not visible


## Item names currently shown in the grid, in slot order.
func get_displayed_item_names() -> Array[String]:
	var names: Array[String] = []
	if inventory == null:
		return names
	for stack in inventory.get_slots():
		if stack != null and not stack.is_empty():
			names.append(stack.definition.display_name)
	return names


func _bind_inventory() -> void:
	var node := get_tree().get_first_node_in_group("player_inventory")
	if node is InventoryComponent:
		inventory = node
		if not inventory.inventory_changed.is_connected(_rebuild):
			inventory.inventory_changed.connect(_rebuild)
		if not inventory.item_added.is_connected(_on_item_changed):
			inventory.item_added.connect(_on_item_changed)
		if not inventory.item_removed.is_connected(_on_item_changed):
			inventory.item_removed.connect(_on_item_changed)
		if not inventory.inventory_full.is_connected(_on_inventory_full):
			inventory.inventory_full.connect(_on_inventory_full)
		_rebuild()


func _rebuild() -> void:
	if inventory == null:
		return
	for child in _grid.get_children():
		_grid.remove_child(child)
		child.queue_free()

	var slots := inventory.get_slots()
	for i in slots.size():
		_grid.add_child(_make_slot(slots[i], i))
	_count.text = "%d / %d SLOTS" % [
		inventory.get_used_slot_count(),
		inventory.slot_count,
	]


func _make_slot(stack: ItemStack, index: int) -> Control:
	var filled := stack != null and not stack.is_empty()

	var panel := PanelContainer.new()
	panel.custom_minimum_size = SLOT_MIN_SIZE
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override("panel", UITheme.slot_style(filled))

	var margin := MarginContainer.new()
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", 6)
	margin.add_theme_constant_override("margin_top", 5)
	margin.add_theme_constant_override("margin_right", 5)
	margin.add_theme_constant_override("margin_bottom", 5)
	panel.add_child(margin)

	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 5)
	margin.add_child(row)

	var swatch := ColorRect.new()
	swatch.custom_minimum_size = Vector2(3, 0)
	swatch.mouse_filter = Control.MOUSE_FILTER_IGNORE
	swatch.color = (
		UITheme.category_color(stack.definition.category)
		if filled
		else Color(UITheme.BORDER.r, UITheme.BORDER.g, UITheme.BORDER.b, 0.45)
	)
	row.add_child(swatch)

	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 0)
	row.add_child(box)

	var top := HBoxContainer.new()
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_theme_constant_override("separation", 4)
	box.add_child(top)

	var name_label := Label.new()
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	name_label.add_theme_font_size_override("font_size", 10)
	name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(name_label)

	var index_label := Label.new()
	index_label.text = "%02d" % (index + 1)
	index_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	index_label.add_theme_font_size_override("font_size", 9)
	index_label.add_theme_color_override("font_color", UITheme.TEXT_DIM)
	index_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(index_label)

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(spacer)

	var quantity_label := Label.new()
	quantity_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	quantity_label.add_theme_font_size_override("font_size", 11)
	quantity_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(quantity_label)

	if filled:
		name_label.text = stack.definition.display_name
		name_label.add_theme_color_override("font_color", UITheme.TEXT)
		quantity_label.text = "x%d" % stack.quantity
		quantity_label.add_theme_color_override("font_color", UITheme.AMBER)
	else:
		name_label.text = "-"
		name_label.add_theme_color_override("font_color", UITheme.TEXT_DIM)
		quantity_label.text = ""

	return panel


func _on_item_changed(_item_id: StringName, _quantity: int) -> void:
	_status.text = ""


func _on_inventory_full() -> void:
	_status.text = "INVENTORY FULL"
