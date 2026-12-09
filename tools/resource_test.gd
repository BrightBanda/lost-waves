## Headless resource-collection test: walk up to a deposit, collect it across
## several interactions, and check cooldown and depletion behavior.
##   godot --headless --path . res://tools/resource_test.tscn
## Exits non-zero on any failed check.
extends Node

const LEVEL := "res://src/levels/test_world.tscn"
const SETTLE_FRAMES := 20
const PLAYER_POS := Vector3(0.0, 0.1, -4.5)

var _level: Node3D
var _player: Player
var _node: ResourceNode
var _stage: int = 0
var _wait: int = SETTLE_FRAMES
var _failures: Array[String] = []
var _collected_events: int = 0


func _ready() -> void:
	_level = (load(LEVEL) as PackedScene).instantiate() as Node3D
	add_child(_level)

	_player = _level.get_node_or_null("Player") as Player
	_node = _level.get_node_or_null("ScrapDeposit") as ResourceNode
	if _player == null or _node == null:
		_fail("test world is missing the Player or the ScrapDeposit")
		_finish()
		return

	_node.collected.connect(_on_collected)
	_player.global_position = PLAYER_POS
	_player.rotation.y = 0.0
	_player.velocity = Vector3.ZERO


func _physics_process(_delta: float) -> void:
	if _player == null or _node == null:
		return
	if _wait > 0:
		_wait -= 1
		return

	match _stage:
		0:
			_stage_first_collection()
		1:
			_stage_after_cooldown()
		2:
			_stage_deplete()
		3:
			_stage_stays_depleted()


func _stage_first_collection() -> void:
	_check(_player.interaction.focused == _node, "facing the deposit focuses it")
	_check(_player.interaction.get_prompt() == "Collect Scrap Deposit", "prompt names the resource")
	_check(_node.available_quantity == 6, "deposit starts with six units")
	_check(_player.interaction.try_interact(), "interacting collects from the deposit")
	_check(_player.inventory.get_item_count(&"scrap_metal") == 2, "two scrap enter the inventory")
	_check(_node.available_quantity == 4, "deposit loses the collected amount")
	_check(_collected_events == 1, "collected signal fired once")
	_check(not _node.can_interact(_player), "collection cooldown blocks a second grab")
	_next()


func _stage_after_cooldown() -> void:
	_check(_node.can_interact(_player), "deposit becomes collectable after the cooldown")
	_check(_player.interaction.focused == _node, "focus returns after the cooldown")
	_check(_player.interaction.try_interact(), "a second collection succeeds")
	_check(_player.inventory.get_item_count(&"scrap_metal") == 4, "the second yield is added")
	_check(_node.available_quantity == 2, "remaining quantity drops to two")
	_next()


func _stage_deplete() -> void:
	_check(_player.interaction.try_interact(), "the final collection succeeds")
	_check(_player.inventory.get_item_count(&"scrap_metal") == 6, "all six units are collected")
	_check(_node.available_quantity == 0, "the deposit has no units left")
	_check(not _node.visible, "a depleted deposit is hidden")
	_check(_collected_events == 3, "collected fired once per yield")
	_next()


func _stage_stays_depleted() -> void:
	_check(not _node.can_interact(_player), "a depleted deposit refuses interaction")
	_check(not _player.interaction.try_interact(), "interacting with an empty deposit fails")
	_check(_player.inventory.get_item_count(&"scrap_metal") == 6, "no extra scrap is granted")
	_finish()


func _next() -> void:
	_stage += 1
	_wait = SETTLE_FRAMES


func _on_collected(_amount: int, _remaining: int) -> void:
	_collected_events += 1


func _check(condition: bool, label: String) -> void:
	print("  ", "ok   " if condition else "FAIL ", label)
	if not condition:
		_failures.append(label)


func _fail(label: String) -> void:
	_failures.append(label)


func _finish() -> void:
	if _failures.is_empty():
		print("RESOURCE TEST PASSED")
		get_tree().quit(0)
	else:
		for failure in _failures:
			printerr("RESOURCE TEST FAILED: ", failure)
		get_tree().quit(1)
