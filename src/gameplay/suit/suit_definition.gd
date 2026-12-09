## Tuning for the suit survival simulation. Static data only; create instances
## as .tres files under src/data/suit/. See docs/SUIT_HEALTH.md.
class_name SuitDefinition
extends Resource

## Oxygen supply in seconds.
@export_range(1.0, 1000.0) var max_oxygen: float = 180.0
@export_range(0.0, 20.0) var oxygen_drain_per_second: float = 0.6
@export_range(0.0, 1000.0) var low_oxygen_threshold: float = 30.0
@export_range(0.0, 50.0) var suffocation_damage_per_second: float = 4.0

@export var normal_temperature: float = 21.0
@export_range(1.0, 100.0) var max_safe_temperature: float = 35.0
@export_range(1.0, 100.0) var heat_damage_threshold: float = 42.0
@export_range(0.0, 20.0) var temperature_regulation_per_second: float = 0.4
@export_range(0.0, 50.0) var heat_damage_per_second: float = 5.0

@export_range(1.0, 100.0) var max_contamination: float = 100.0
@export_range(0.0, 100.0) var contamination_warning_threshold: float = 60.0
@export_range(0.0, 50.0) var contamination_damage_per_second: float = 3.0

@export_range(1.0, 100.0) var max_integrity: float = 100.0
@export_range(0.0, 100.0) var integrity_warning_threshold: float = 40.0

## Survival simulation runs at this interval, not every rendered frame.
@export_range(0.1, 10.0) var update_interval: float = 0.5


func is_valid() -> bool:
	return (
		max_oxygen > 0.0
		and max_contamination > 0.0
		and max_integrity > 0.0
		and update_interval > 0.0
	)
