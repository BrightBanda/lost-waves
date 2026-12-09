class_name RadioStation
extends Node3D

## The station definition resource.
@export var definition: RadioStationDefinition

## Current upgrade tier (0 = base).
@export var upgrade_tier: int = 0

## Reference to the power component (optional, can be child node).
@export_node_path("PowerComponent") var power_path: NodePath

## Whether the station is operational (powered and not damaged).
var is_operational: bool = false

## The calculated current range based on power and tier.
var current_range: float = 0.0

## Power component reference (resolved at runtime).
var _power: PowerComponent = null

signal station_activated(station_id: StringName)
signal station_deactivated(station_id: StringName)
signal range_changed(old_range: float, new_range: float)
signal upgrade_changed(old_tier: int, new_tier: int)
signal power_status_changed(operational: bool)

func _ready() -> void:
	if power_path != NodePath(""):
		_power = get_node_or_null(power_path) as PowerComponent
	else:
		# Try to find a PowerComponent child
		_power = find_child("PowerComponent") as PowerComponent
	
	if definition != null:
		_update_range()
	
	# Check initial operational status
	_check_operational()
	
	# Register with RadioNetwork if available
	if RadioNetworkSystem != null and definition != null:
		RadioNetworkSystem.register_station(self)

func _exit_tree() -> void:
	# Unregister from RadioNetwork when removed
	if RadioNetworkSystem != null and definition != null:
		RadioNetworkSystem.unregister_station(definition.station_id)

func _physics_process(delta: float) -> void:
	if _power != null:
		_power.advance(delta)
		_check_operational()
		_update_range()

## Attempts to upgrade the station to the next tier.
## Returns true if upgrade succeeded.
func try_upgrade() -> bool:
	if definition == null:
		return false
	
	var max_tier := definition.upgrade_tiers.size()
	if upgrade_tier >= max_tier - 1:
		return false # Already at max tier
	
	var old_tier := upgrade_tier
	upgrade_tier += 1
	_update_range()
	upgrade_changed.emit(old_tier, upgrade_tier)
	return true

## Sets the upgrade tier directly (for save/load).
func set_upgrade_tier(tier: int) -> void:
	if definition == null:
		return
	var max_tier := definition.upgrade_tiers.size()
	upgrade_tier = clamp(tier, 0, max_tier - 1)
	_update_range()

func _check_operational() -> void:
	var was_operational := is_operational
	
	if definition == null:
		is_operational = false
	elif definition.is_primary:
		# Primary tower needs minimum power to operate
		is_operational = _has_minimum_power()
	else:
		# Relays need power for their current tier
		is_operational = _has_power_for_tier()
	
	if is_operational != was_operational:
		power_status_changed.emit(is_operational)
		if is_operational:
			station_activated.emit(definition.station_id)
		else:
			station_deactivated.emit(definition.station_id)

func _has_minimum_power() -> bool:
	if _power == null:
		return false
	return _power.can_operate() and _power.stored_energy >= definition.base_power_cost

func _has_power_for_tier() -> bool:
	if _power == null or definition == null:
		return false
	
	if upgrade_tier >= definition.upgrade_tiers.size():
		return false
	
	var tier_data: Dictionary = definition.upgrade_tiers[upgrade_tier]
	var required_power: float = tier_data.get("power_cost", definition.base_power_cost)
	
	return _power.can_operate() and _power.stored_energy >= required_power

func _update_range() -> void:
	if definition == null:
		return
	
	var old_range: float = current_range
	
	if upgrade_tier >= definition.upgrade_tiers.size():
		# At max tier, use max range if powered, otherwise base
		if _has_power_for_tier():
			current_range = definition.max_range
		else:
			current_range = definition.base_range
	else:
		var tier_data: Dictionary = definition.upgrade_tiers[upgrade_tier]
		var tier_range: float = tier_data.get("range", definition.base_range)
		var tier_power: float = tier_data.get("power_cost", definition.base_power_cost)
		
		if _power != null and _power.stored_energy >= tier_power:
			current_range = tier_range
		else:
			current_range = definition.base_range
	
	if abs(current_range - old_range) > 0.01:
		range_changed.emit(old_range, current_range)

## Returns true if this station currently provides coverage at the given position.
func covers_position(global_pos: Vector3) -> bool:
	if not is_operational:
		return false
	return global_position.distance_to(global_pos) <= current_range

func get_save_data() -> Dictionary:
	return {
		"station_id": definition.station_id if definition else "",
		"upgrade_tier": upgrade_tier,
		"is_operational": is_operational,
		"current_range": current_range,
		"power": _power.get_save_data() if _power != null else {},
	}

func load_save_data(data: Dictionary) -> void:
	if definition != null:
		upgrade_tier = data.get("upgrade_tier", 0)
		is_operational = data.get("is_operational", false)
		current_range = data.get("current_range", current_range)
		if _power != null:
			_power.load_save_data(data.get("power", {}))

