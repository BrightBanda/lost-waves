## Headless smoke test: loads the playground, lets the controller settle and
## checks that the player, state machine, movement data and camera are wired up.
##   godot --headless --path . res://tools/smoke_test.tscn
## Exits non-zero on failure.
extends Node

const LEVEL := "res://src/levels/playground.tscn"
const RUN_SECONDS := 2.0

var _level: Node3D
var _time: float = 0.0


func _ready() -> void:
	_level = (load(LEVEL) as PackedScene).instantiate() as Node3D
	add_child(_level)


func _process(delta: float) -> void:
	_time += delta
	if _time < RUN_SECONDS:
		return

	var failures: Array[String] = []
	var player := _level.get_node_or_null("Player") as Player
	_check(player != null, "player exists", failures)
	if player:
		_check(player.data != null, "movement data is assigned", failures)
		_check(player.state_machine != null, "state machine exists", failures)
		_check(player.state_machine.current_state != null, "state machine started", failures)
		_check(player.is_on_floor(), "player is on the floor (y=%.2f)" % player.global_position.y, failures)
		_check(player.global_position.y > -1.0, "player did not fall through the floor", failures)
		_check(player.velocity.is_finite(), "velocity is finite", failures)
		_check(player.camera != null, "camera component exists", failures)
		if player.camera:
			_check(player.camera.camera.current, "camera is current", failures)
			_check(player.camera.camera.fov > 0.0, "camera has a field of view", failures)
			_check(player.camera.mouse_sensitivity > 0.0, "mouse sensitivity is positive", failures)
		_check(player.interaction != null, "interaction component exists", failures)
		if player.interaction:
			_check(player.interaction.ray != null, "interaction ray exists", failures)
		_check(InputMap.has_action("interact"), "interact action exists", failures)
		_check(player.inventory != null, "inventory component exists", failures)
		if player.inventory:
			_check(player.inventory.slot_count > 0, "inventory has slots", failures)
			_check(player.inventory.item_database != null, "inventory has an item database", failures)
		_check(InputMap.has_action("inventory"), "inventory action exists", failures)
		_check(player.crafting != null, "crafting system exists", failures)
		if player.crafting:
			_check(player.crafting.inventory == player.inventory, "crafting uses the player inventory", failures)
			_check(player.crafting.recipe_database != null, "crafting has a recipe database", failures)
			_check(not player.crafting.get_recipes().is_empty(), "crafting has recipes", failures)
		_check(InputMap.has_action("crafting"), "crafting action exists", failures)
		var capsule := player.collision.shape as CapsuleShape3D
		_check(capsule != null, "collision capsule exists", failures)
		if capsule:
			_check(
				is_equal_approx(capsule.height, player.data.stand_height),
				"capsule matches standing height (%.2f)" % capsule.height,
				failures
			)

	if failures.is_empty():
		print("SMOKE TEST PASSED")
		get_tree().quit(0)
	else:
		for failure in failures:
			printerr("SMOKE TEST FAILED: ", failure)
		get_tree().quit(1)


func _check(condition: bool, label: String, failures: Array[String]) -> void:
	if not condition:
		failures.append(label)
