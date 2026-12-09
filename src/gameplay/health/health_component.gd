## Player health. Owns hit points, damage, healing and the death state. Suit
## exposure and hazards call apply_damage(); they never edit `health` directly.
## The player controller turns `died` into EventBus.player_died / game over.
class_name HealthComponent
extends Node

## `current` of `maximum` health.
signal health_changed(current: float, maximum: float)
## `amount` damage was actually applied.
signal damaged(amount: float, source: StringName)
## `amount` health was restored.
signal healed(amount: float)
## Health reached zero. Emitted once per life.
signal died

@export_range(1.0, 1000.0) var max_health: float = 100.0

var health: float = 100.0
var is_dead: bool = false


func _ready() -> void:
	reset()


## Restores full health and clears the death state.
func reset() -> void:
	health = max_health
	is_dead = false
	health_changed.emit(health, max_health)


## Applies up to `amount` damage and returns how much was actually applied.
func apply_damage(amount: float, source: StringName = &"unknown") -> float:
	if is_dead or amount <= 0.0:
		return 0.0

	var before := health
	health = maxf(health - amount, 0.0)
	var applied := before - health
	if applied <= 0.0:
		return 0.0

	damaged.emit(applied, source)
	health_changed.emit(health, max_health)

	if health <= 0.0:
		is_dead = true
		died.emit()
	return applied


## Restores up to `amount` health and returns how much was actually healed.
func heal(amount: float) -> float:
	if is_dead or amount <= 0.0:
		return 0.0

	var before := health
	health = minf(health + amount, max_health)
	var applied := health - before
	if applied <= 0.0:
		return 0.0

	healed.emit(applied)
	health_changed.emit(health, max_health)
	return applied


## Sets health directly for save/load or scripted setup. Does not revive.
func set_health(value: float) -> void:
	if is_dead:
		return
	health = clampf(value, 0.0, max_health)
	health_changed.emit(health, max_health)
	if health <= 0.0:
		is_dead = true
		died.emit()
