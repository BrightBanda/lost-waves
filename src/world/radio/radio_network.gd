class_name RadioNetwork
extends Node

## Registry of all known radio stations by their stable ID.
var _stations: Dictionary = {}

## Currently covered regions/positions (simplified as a list of covered station IDs for now).
var _covered_station_ids: Array[StringName] = []

signal station_registered(station_id: StringName)
signal station_unregistered(station_id: StringName)
signal station_status_changed(station_id: StringName, operational: bool)
signal coverage_changed(covered_station_ids: Array[StringName])

## Registers a station with the network.
func register_station(station: RadioStation) -> void:
	if station == null or station.definition == null:
		push_error("RadioNetwork: Cannot register station with null definition")
		return
	
	var id: StringName = station.definition.station_id
	if id == "":
		push_error("RadioNetwork: Station has empty station_id")
		return
	
	if _stations.has(id):
		push_error("RadioNetwork: Station with id '%s' already registered" % id)
		return
	
	_stations[id] = station
	
	# Connect to station signals
	station.station_activated.connect(_on_station_activated.bind(id))
	station.station_deactivated.connect(_on_station_deactivated.bind(id))
	station.range_changed.connect(_on_station_range_changed.bind(id))
	
	station_registered.emit(id)
	_recalculate_coverage()

## Unregisters a station from the network.
func unregister_station(station_id: StringName) -> void:
	if not _stations.has(station_id):
		return
	
	var station: RadioStation = _stations[station_id]
	station.station_activated.disconnect(_on_station_activated.bind(station_id))
	station.station_deactivated.disconnect(_on_station_deactivated.bind(station_id))
	station.range_changed.disconnect(_on_station_range_changed.bind(station_id))
	
	_stations.erase(station_id)
	_covered_station_ids.erase(station_id)
	
	station_unregistered.emit(station_id)
	_recalculate_coverage()

## Returns the station with the given ID, or null if not found.
func get_station(station_id: StringName) -> RadioStation:
	return _stations.get(station_id, null)

## Returns true if the given position is covered by any operational station.
func is_position_covered(global_pos: Vector3) -> bool:
	for station in _stations.values():
		if station.is_operational and station.covers_position(global_pos):
			return true
	return false

## Returns the best (strongest) signal at the given position.
## Returns a dictionary with station_id, range, and signal_strength (0-1).
func get_signal_at(global_pos: Vector3) -> Dictionary:
	var best_signal: Dictionary = {"station_id": StringName(""), "range": 0.0, "strength": 0.0}
	
	for station in _stations.values():
		if not station.is_operational:
			continue
		
		var dist: float = station.global_position.distance_to(global_pos)
		if dist <= station.current_range:
			# Signal strength falls off with distance
			var strength: float = 1.0 - (dist / station.current_range)
			if strength > best_signal.strength:
				best_signal = {
					"station_id": station.definition.station_id,
					"range": station.current_range,
					"strength": strength,
				}
	
	return best_signal

## Returns all stations that cover the given position.
func get_covering_stations(global_pos: Vector3) -> Array[RadioStation]:
	var result: Array[RadioStation] = []
	for station in _stations.values():
		if station.is_operational and station.covers_position(global_pos):
			result.append(station)
	return result

## Returns all registered stations.
func get_all_stations() -> Array[RadioStation]:
	var result: Array[RadioStation] = []
	for station in _stations.values():
		result.append(station)
	return result

## Returns all operational stations.
func get_operational_stations() -> Array[RadioStation]:
	var result: Array[RadioStation] = []
	for station in _stations.values():
		if station.is_operational:
			result.append(station)
	return result

## Forces a coverage recalculation and emits the signal.
func _recalculate_coverage() -> void:
	_covered_station_ids.clear()
	for station in _stations.values():
		if station.is_operational:
			_covered_station_ids.append(station.definition.station_id)
	coverage_changed.emit(_covered_station_ids.duplicate())

func _on_station_activated(station_id: StringName) -> void:
	station_status_changed.emit(station_id, true)
	_recalculate_coverage()

func _on_station_deactivated(station_id: StringName) -> void:
	station_status_changed.emit(station_id, false)
	_recalculate_coverage()

func _on_station_range_changed(station_id: StringName, old_range: float, new_range: float) -> void:
	_recalculate_coverage()

## Save/load support
func get_save_data() -> Dictionary:
	var data: Dictionary = {}
	for station in _stations.values():
		data[station.definition.station_id] = station.get_save_data()
	return {
		"stations": data,
	}

func load_save_data(data: Dictionary) -> void:
	var stations_data: Dictionary = data.get("stations", {})
	for station_id in stations_data:
		if _stations.has(station_id):
			_stations[station_id].load_save_data(stations_data[station_id])
	_recalculate_coverage()

