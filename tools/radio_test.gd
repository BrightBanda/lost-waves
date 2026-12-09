class_name RadioTest
extends Node

## Test the radio station and power systems.

var radio_network: RadioNetwork

func _ready() -> void:
	radio_network = RadioNetworkSystem
	var all_passed: bool = true
	
	print("=== RADIO & POWER TESTS ===")
	
	# Wait for stations to register
	await get_tree().process_frame
	
	# Test 1: RadioNetwork autoload exists
	if radio_network != null:
		print("  ok   RadioNetwork autoload exists")
	else:
		print("  FAIL RadioNetwork autoload missing")
		all_passed = false
	
	# Test 2: Stations register automatically
	if _test_stations_registered():
		print("  ok   Primary tower and relay station registered")
	else:
		print("  FAIL Stations not registered")
		all_passed = false
	
	# Test 3: Primary tower has correct definition
	if _test_primary_tower_definition():
		print("  ok   Primary tower definition correct")
	else:
		print("  FAIL Primary tower definition incorrect")
		all_passed = false
	
	# Test 4: Relay station has correct definition
	if _test_relay_station_definition():
		print("  ok   Relay station definition correct")
	else:
		print("  FAIL Relay station definition incorrect")
		all_passed = false
	
	# Test 5: Signal coverage at player spawn
	if _test_signal_coverage():
		print("  ok   Signal coverage works at player spawn")
	else:
		print("  FAIL Signal coverage broken")
		all_passed = false
	
	# Test 6: Power component advances
	if _test_power_component():
		print("  ok   Power component advances correctly")
	else:
		print("  FAIL Power component broken")
		all_passed = false
	
	if all_passed:
		print("RADIO & POWER TESTS PASSED")
		get_tree().quit(0)
	else:
		print("RADIO & POWER TESTS FAILED")
		get_tree().quit(1)

func _test_radio_network_exists() -> bool:
	return radio_network != null and radio_network.is_class("RadioNetwork")

func _test_stations_registered() -> bool:
	var stations = radio_network.get_all_stations()
	if stations.size() != 2:
		print("    Expected 2 stations, got %d" % stations.size())
		return false
	
	var has_primary = false
	var has_relay = false
	for station in stations:
		if station.definition.station_id == "primary_tower":
			has_primary = true
		elif station.definition.station_id == "relay_alpha":
			has_relay = true
	
	return has_primary and has_relay

func _test_primary_tower_definition() -> bool:
	var station = radio_network.get_station("primary_tower")
	if station == null:
		return false
	
	var def = station.definition
	return def.station_id == "primary_tower" and def.is_primary == true and def.base_range == 50.0 and def.max_range == 300.0

func _test_relay_station_definition() -> bool:
	var station = radio_network.get_station("relay_alpha")
	if station == null:
		return false
	
	var def = station.definition
	return def.station_id == "relay_alpha" and def.is_primary == false and def.base_range == 30.0 and def.max_range == 150.0

func _test_signal_coverage() -> bool:
	var player_pos = Vector3(0, 0.1, 4)
	return radio_network.is_position_covered(player_pos)

func _test_power_component() -> bool:
	var station = radio_network.get_station("primary_tower")
	if station == null or station._power == null:
		return false
	
	var power = station._power
	var initial_energy = power.stored_energy
	
	power.advance(1.0)
	
	return power.stored_energy > initial_energy

