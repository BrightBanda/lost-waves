## Suit survival simulation: oxygen, temperature, contamination and integrity.
##
## Exposure sources call the `apply_*` helpers; the suit never edits health
## fields directly. It applies damage through the linked HealthComponent and
## emits warnings for the HUD and audio. The simulation advances on a controlled
## interval (`SuitDefinition.update_interval`) instead of every frame.
##
## See docs/SUIT_HEALTH.md.
class_name SuitComponent
extends Node

signal suit_changed
signal warnings_changed(warnings: Array)

@export var definition: SuitDefinition
@export var health: HealthComponent
## Run the survival simulation automatically. Tests can switch this off and
## call advance(seconds) with exact values.
@export var auto_update: bool = true

var oxygen: float = 0.0
var temperature: float = 0.0
var contamination: float = 0.0
var integrity: float = 0.0

var _accumulator: float = 0.0
var _warning_signature: String = ""


func _ready() -> void:
	reset()


func _process(delta: float) -> void:
	if not auto_update or definition == null:
		return
	_accumulator += delta
	var interval := definition.update_interval
	if interval <= 0.0 or _accumulator < interval:
		return
	var elapsed := _accumulator
	_accumulator = 0.0
	advance(elapsed)


## Advances the simulation by `seconds`, applying drain, regulation and damage.
func advance(seconds: float) -> void:
	if definition == null or seconds <= 0.0:
		return

	oxygen = maxf(oxygen - definition.oxygen_drain_per_second * seconds, 0.0)
	_regulate_temperature(seconds)

	var protection := get_damage_multiplier()
	var suffocation := 0.0
	if oxygen <= 0.0:
		suffocation = definition.suffocation_damage_per_second * seconds * protection
	if suffocation > 0.0:
		_apply_suit_damage(suffocation, &"suffocation")

	var heat := 0.0
	if temperature >= definition.heat_damage_threshold:
		heat = definition.heat_damage_per_second * seconds * protection
	if heat > 0.0:
		_apply_suit_damage(heat, &"heat")

	var toxins := 0.0
	if contamination >= definition.max_contamination:
		toxins = definition.contamination_damage_per_second * seconds * protection
	if toxins > 0.0:
		_apply_suit_damage(toxins, &"contamination")

	_after_change()


func consume_oxygen(amount: float) -> void:
	if definition == null or amount <= 0.0:
		return
	oxygen = maxf(oxygen - amount, 0.0)
	_after_change()


func restore_oxygen(amount: float) -> void:
	if definition == null or amount <= 0.0:
		return
	oxygen = minf(oxygen + amount, definition.max_oxygen)
	_after_change()


func apply_heat(amount: float) -> void:
	if amount <= 0.0:
		return
	temperature = clampf(temperature + amount, -50.0, 100.0)
	_after_change()


func cool(amount: float) -> void:
	if amount <= 0.0:
		return
	temperature = clampf(temperature - amount, -50.0, 100.0)
	_after_change()


func apply_contamination(amount: float) -> void:
	if definition == null or amount <= 0.0:
		return
	contamination = minf(contamination + amount, definition.max_contamination)
	_after_change()


func decontaminate(amount: float) -> void:
	if amount <= 0.0:
		return
	contamination = maxf(contamination - amount, 0.0)
	_after_change()


func damage_integrity(amount: float) -> void:
	if definition == null or amount <= 0.0:
		return
	integrity = maxf(integrity - amount, 0.0)
	_after_change()


func repair_integrity(amount: float) -> void:
	if definition == null or amount <= 0.0:
		return
	integrity = minf(integrity + amount, definition.max_integrity)
	_after_change()


## Restores the suit to full oxygen, normal temperature and no contamination.
func reset() -> void:
	if definition == null:
		push_error("SuitComponent needs a SuitDefinition.")
		return
	oxygen = definition.max_oxygen
	temperature = definition.normal_temperature
	contamination = 0.0
	integrity = definition.max_integrity
	_accumulator = 0.0
	_warning_signature = "<reset>"
	_after_change()


## Extra damage taken while the suit is compromised: 1.0 at full integrity,
## up to 2.0 at zero integrity.
func get_damage_multiplier() -> float:
	if definition == null or definition.max_integrity <= 0.0:
		return 1.0
	var wear := 1.0 - integrity / definition.max_integrity
	return maxf(1.0, 1.0 + wear)


## Human-readable warnings in priority order, ready for the HUD/audio layer.
func get_warnings() -> Array[String]:
	var warnings: Array[String] = []
	if definition == null:
		return warnings

	if oxygen <= 0.0:
		warnings.append("OXYGEN DEPLETED")
	elif oxygen <= definition.low_oxygen_threshold:
		warnings.append("OXYGEN LOW")

	if temperature >= definition.heat_damage_threshold:
		warnings.append("TEMPERATURE CRITICAL")
	elif temperature > definition.max_safe_temperature:
		warnings.append("TEMPERATURE HIGH")

	if contamination >= definition.max_contamination:
		warnings.append("CONTAMINATION CRITICAL")
	elif contamination >= definition.contamination_warning_threshold:
		warnings.append("CONTAMINATION HIGH")

	if integrity <= 0.0:
		warnings.append("SUIT INTEGRITY FAILED")
	elif integrity <= definition.integrity_warning_threshold:
		warnings.append("SUIT INTEGRITY LOW")

	return warnings


## True when any reading is in its damage/death band.
func is_critical() -> bool:
	if definition == null:
		return false
	return (
		oxygen <= 0.0
		or temperature >= definition.heat_damage_threshold
		or contamination >= definition.max_contamination
		or integrity <= 0.0
	)


func _regulate_temperature(seconds: float) -> void:
	if definition == null:
		return
	var rate := definition.temperature_regulation_per_second * seconds
	var normal := definition.normal_temperature
	if temperature > normal:
		temperature = maxf(temperature - rate, normal)
	elif temperature < normal:
		temperature = minf(temperature + rate, normal)


func _apply_suit_damage(amount: float, source: StringName) -> void:
	if health == null or amount <= 0.0:
		return
	health.apply_damage(amount, source)


func _after_change() -> void:
	var warnings := get_warnings()
	var signature := "|".join(warnings)
	if signature != _warning_signature:
		_warning_signature = signature
		warnings_changed.emit(warnings)
	suit_changed.emit()
