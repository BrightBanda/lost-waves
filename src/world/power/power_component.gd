class_name PowerComponent
extends Node

## Power generation rate in watts.
@export var generation_rate: float = 0.0

## Maximum stored energy in joules (capacity).
@export var max_capacity: float = 1000.0

## Current stored energy in joules.
@export var stored_energy: float = 0.0

## Power consumption rate in watts (for consumers).
@export var consumption_rate: float = 0.0

## Whether this component is a generator (produces power).
@export var is_generator: bool = false

## Whether this component is a consumer (uses power).
@export var is_consumer: bool = false

## Whether this component is a battery (stores power).
@export var is_battery: bool = false

## Minimum stored energy required for consumer to operate.
@export var min_operating_energy: float = 0.0

signal power_changed(previous_stored: float, current_stored: float)
signal generation_changed(rate: float)
signal consumption_changed(rate: float)
signal depleted()
signal fully_charged()

func _ready() -> void:
	stored_energy = clamp(stored_energy, 0.0, max_capacity)

## Advances the power simulation by delta seconds.
## Returns the actual energy change.
func advance(delta: float) -> float:
	if delta <= 0.0:
		return 0.0
	
	var previous_stored := stored_energy
	var energy_change := 0.0
	
	if is_generator and generation_rate > 0.0:
		energy_change += generation_rate * delta
	
	if is_consumer and consumption_rate > 0.0:
		var available_for_consumption: float = stored_energy
		if available_for_consumption >= min_operating_energy:
			var consumption_amount: float = min(consumption_rate * delta, available_for_consumption - min_operating_energy)
			if consumption_amount > 0.0:
				energy_change -= consumption_amount
		else:
			# Not enough energy to operate
			pass
	
	stored_energy = clamp(stored_energy + energy_change, 0.0, max_capacity)
	
	if stored_energy != previous_stored:
		power_changed.emit(previous_stored, stored_energy)
	
	if stored_energy <= 0.0 and previous_stored > 0.0:
		depleted.emit()
	elif stored_energy >= max_capacity and previous_stored < max_capacity:
		fully_charged.emit()
	
	return stored_energy - previous_stored

## Adds energy to storage (e.g., from external generator).
func add_energy(amount: float) -> float:
	if amount <= 0.0:
		return 0.0
	var previous := stored_energy
	stored_energy = clamp(stored_energy + amount, 0.0, max_capacity)
	var added := stored_energy - previous
	if added > 0.0:
		power_changed.emit(previous, stored_energy)
		if stored_energy >= max_capacity:
			fully_charged.emit()
	return added

## Removes energy from storage (e.g., for external consumer).
func remove_energy(amount: float) -> float:
	if amount <= 0.0:
		return 0.0
	var previous := stored_energy
	stored_energy = clamp(stored_energy - amount, 0.0, max_capacity)
	var removed := previous - stored_energy
	if removed > 0.0:
		power_changed.emit(previous, stored_energy)
		if stored_energy <= 0.0:
			depleted.emit()
	return removed

## Sets generation rate at runtime.
func set_generation_rate(rate: float) -> void:
	generation_rate = max(0.0, rate)
	generation_changed.emit(generation_rate)

## Sets consumption rate at runtime.
func set_consumption_rate(rate: float) -> void:
	consumption_rate = max(0.0, rate)
	consumption_changed.emit(consumption_rate)

## Returns the current fill ratio (0.0 to 1.0).
func get_fill_ratio() -> float:
	if max_capacity <= 0.0:
		return 0.0
	return stored_energy / max_capacity

## Returns true if the consumer can operate (has minimum energy).
func can_operate() -> bool:
	if not is_consumer:
		return true
	return stored_energy >= min_operating_energy

## Returns available power for consumers (generation + discharge rate limit).
## For simplicity, we allow full discharge up to stored energy per tick.
func get_available_power(delta: float) -> float:
	var available := stored_energy
	if is_generator:
		available += generation_rate * delta
	return max(0.0, available - min_operating_energy)

func get_save_data() -> Dictionary:
	return {
		"generation_rate": generation_rate,
		"max_capacity": max_capacity,
		"stored_energy": stored_energy,
		"consumption_rate": consumption_rate,
		"is_generator": is_generator,
		"is_consumer": is_consumer,
		"is_battery": is_battery,
		"min_operating_energy": min_operating_energy,
	}

func load_save_data(data: Dictionary) -> void:
	generation_rate = data.get("generation_rate", generation_rate)
	max_capacity = data.get("max_capacity", max_capacity)
	stored_energy = clamp(data.get("stored_energy", stored_energy), 0.0, max_capacity)
	consumption_rate = data.get("consumption_rate", consumption_rate)
	is_generator = data.get("is_generator", is_generator)
	is_consumer = data.get("is_consumer", is_consumer)
	is_battery = data.get("is_battery", is_battery)
	min_operating_energy = data.get("min_operating_energy", min_operating_energy)

