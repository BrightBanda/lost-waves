## Basic inventory panel. Reads an InventoryComponent through the
## `player_inventory` group and renders its fixed slots. Never edits slots.
##
## Press the `inventory` action (I) to show or hide it. See docs/INVENTORY.md.
class_name InventoryUI
extends Control

const SLOT_MIN_SIZE := Vector2(74, 52)
const EMPTY_LABEL := "-"

@export var toggle_action: StringName = &"inventory"
## Start shown so the Phase 2 build can be tested immediately.
@export var start_visible: bool = true

var inventory: InventoryComponent

@onready var _grid: GridContainer = $Panel/Margin/VBox/Grid
@onready var _title: Label = $Panel/Margin/VBox/Title
@onready var _status: Label = $Panel/Margin/VBox/Status
@onready var _hint: Label = $Panel/Margin/VBox/Hint


func _ready() -> void:
	visible = start_visible
	_title.add_theme_color_override("font_color", Color(0.93, 0.72, 0.38))
	_title.add_theme_font_size_override("font_size", 16)
	_hint.add_theme_color_override("font_color", Color(0.55, 0.5, 0.42))
	_hint.add_theme_font_size_override("font_size", 11)
	_status.add_theme_color_override("font_color", Color(0.88, 0.42, 0.32))
	_status.add_theme_font_size_override("font_size", 11)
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
	for child in _grid.get_children():
		var box := child.get_child(0) as VBoxContainer
		if box == null:
			continue
		var name_label := box.get_child(0) as Label
		if name_label != null and name_label.text != EMPTY_LABEL:
			names.append(name_label.text)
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
	for stack in inventory.get_slots():
		_grid.add_child(_make_slot(stack))


func _make_slot(stack: ItemStack) -> Control:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = SLOT_MIN_SIZE
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(box)

	var name_label := Label.new()
	name_label.custom_minimum_size = Vector2(0, 28)
	name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	name_label.add_theme_font_size_override("font_size", 11)
	name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(name_label)

	var quantity_label := Label.new()
	quantity_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	quantity_label.add_theme_font_size_override("font_size", 11)
	quantity_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(quantity_label)

	if stack == null or stack.is_empty():
		name_label.text = EMPTY_LABEL
		name_label.add_theme_color_override("font_color", Color(0.45, 0.42, 0.37))
		quantity_label.text = ""
	else:
		name_label.text = stack.definition.display_name
		name_label.add_theme_color_override("font_color", Color(0.96, 0.8, 0.52))
		quantity_label.text = "x%d" % stack.quantity
		quantity_label.add_theme_color_override("font_color", Color(0.85, 0.85, 0.8))

	return panel


func _on_item_changed(_item_id: StringName, _quantity: int) -> void:
	_status.text = ""


func _on_inventory_full() -> void:
	_status.text = "INVENTORY FULL"
