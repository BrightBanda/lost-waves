## Base class for the states of a node-based StateMachine.
class_name State
extends Node

var state_machine: StateMachine


## Called once by the state machine with the node that owns it.
func setup(_actor: Node) -> void:
	pass


func enter() -> void:
	pass


func physics_update(_delta: float) -> void:
	pass


func exit() -> void:
	pass
