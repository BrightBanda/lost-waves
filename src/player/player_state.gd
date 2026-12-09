class_name PlayerState
extends State

var player: Player


func setup(actor: Node) -> void:
	player = actor as Player


func get_movement_input() -> Vector2:
	return player.get_movement_input()
