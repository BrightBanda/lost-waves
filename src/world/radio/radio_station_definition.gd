class_name RadioStationDefinition
extends Resource

## Unique, stable station ID used for save/load and network registry.
@export var station_id: StringName = ""

## Display name shown in UI.
@export var display_name: String = ""

## Description shown in UI.
@export var description: String = ""

## Base transmission range in meters when powered at minimum.
@export var base_range: float = 50.0

## Maximum transmission range in meters when fully upgraded.
@export var max_range: float = 200.0

## Power required to operate at base range (watts).
@export var base_power_cost: float = 10.0

## Power required to operate at max range (watts).
@export var max_power_cost: float = 50.0

## Whether this is the primary tower (only one per game).
@export var is_primary: bool = false

## Upgrade tier definitions (0 = base, 1 = first upgrade, etc.).
@export var upgrade_tiers: Array[Dictionary] = []

func is_valid() -> bool:
	return station_id != "" and base_range > 0 and max_range >= base_range and base_power_cost >= 0 and max_power_cost >= base_power_cost

