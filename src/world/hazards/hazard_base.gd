## Shared trigger volume for environmental hazards. It finds a
## `SuitComponent` on an entering body and applies its effect at a controlled
## tick interval. Concrete hazards only set the exported defaults.
##
## See docs/SUIT_HEALTH.md.
class_name HazardBase
extends Area3D

signal hazard_entered(body: Node3D)
signal hazard_exited(body: Node3D)

enum Effect {
	CONTAMINATION,
	HEAT,
	INTEGRITY,
}

## Stable id for future save/diagnostic data.
@export var hazard_id: StringName = &""
@export var effect: Effect = Effect.CONTAMINATION
@export_range(0.0, 500.0) var rate_per_second: float = 18.0
@export_range(0.05, 5.0) var tick_interval: float = 0.5

var _bodies: Array[Node3D] = []
var _accumulator: float = 0.0


func _ready() -> void:
	if tick_interval <= 0.0:
		tick_interval = 0.5
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)


func _process(delta: float) -> void:
	if _bodies.is_empty():
		return
	_accumulator += delta
	if _accumulator < tick_interval:
		return
	var elapsed := _accumulator
	_accumulator = 0.0
	for body in _bodies:
		if is_instance_valid(body):
			var suit := body.get_node_or_null("SuitComponent") as SuitComponent
			if suit != null:
				apply_to_suit(suit, elapsed)


## Applies `rate_per_second * seconds` of this hazard's effect. Public so tests
## can verify the effect without waiting for a physics tick.
func apply_to_suit(suit: SuitComponent, seconds: float) -> void:
	if suit == null or seconds <= 0.0:
		return
	var amount := rate_per_second * seconds
	match effect:
		Effect.CONTAMINATION:
			suit.apply_contamination(amount)
		Effect.HEAT:
			suit.apply_heat(amount)
		Effect.INTEGRITY:
			suit.damage_integrity(amount)


func _on_body_entered(body: Node3D) -> void:
	if _bodies.has(body):
		return
	_bodies.append(body)
	hazard_entered.emit(body)


func _on_body_exited(body: Node3D) -> void:
	_bodies.erase(body)
	hazard_exited.emit(body)
