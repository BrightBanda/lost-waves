## Scene-owned spherical planet. Streams fixed-resolution cube-sphere chunks
## from a `PlanetConfig` resource and keeps nearby collision available. No
## autoload and no dependency on gameplay systems, so it can be tested
## headlessly.
##
## See docs/PLANET.md.
class_name PlanetBody
extends Node3D

signal generated(vertex_count: int, triangle_count: int)

@export var config: PlanetConfig
@export var collision_enabled: bool = true
## Optional fallback terrain palette. Used when no biome palette is available.
@export var terrain_material: PlanetTerrainMaterial
## Optional biome definitions. Empty keeps the single-palette terrain.
@export var biome_set: PlanetBiomeSet
## Optional landmark, resource and decoration definitions.
@export var content_set: PlanetContentSet

@onready var chunk_manager: PlanetChunkManager = $PlanetChunkManager
@onready var content_manager: PlanetContentManager = $PlanetContentManager

var _noise: PlanetTerrainNoise
var _biome_map: PlanetBiomeMap
var _biome_materials: Dictionary = {}  # StringName -> Material


func _ready() -> void:
	add_to_group("planets")
	generate()


## Configures streaming and loads the first ring of chunks. `planet_world.gd`
## refreshes again once the player has its actual spawn position.
func generate() -> void:
	if config == null:
		push_error("PlanetBody needs a PlanetConfig resource.")
		return
	if config.planet_radius <= 0.0:
		push_error("PlanetBody config.planet_radius must be positive.")
		return

	var started := Time.get_ticks_usec()
	_noise = PlanetTerrainNoise.new(config)
	_biome_map = PlanetBiomeMap.new(config, biome_set, _noise)
	_biome_materials = _make_biome_materials()
	chunk_manager.configure(
		config,
		_make_material(),
		collision_enabled,
		_biome_map if _biome_map.has_biomes() else null,
		_biome_materials
	)
	content_manager.configure(
		self,
		config,
		_noise,
		_biome_map,
		content_set,
		chunk_manager
	)

	var anchor := to_global(get_surface_point(Vector3.UP))
	chunk_manager.update_streaming(anchor, true)
	content_manager.update_streaming(anchor, true)

	var stats := chunk_manager.get_stats()
	var elapsed_ms := float(Time.get_ticks_usec() - started) / 1000.0
	print(
		"PlanetBody: %d chunks, %d vertices, %d triangles in %.1f ms (seed %d, r %.0f m)" % [
			stats["chunks"],
			stats["vertices"],
			stats["triangles"],
			elapsed_ms,
			config.world_seed,
			config.planet_radius,
		]
	)
	generated.emit(stats["vertices"], stats["triangles"])


## Surface point at a unit direction, including terrain displacement.
func get_surface_point(direction: Vector3) -> Vector3:
	if config == null:
		return Vector3.ZERO
	if _noise == null:
		_noise = PlanetTerrainNoise.new(config)
	var dir := direction.normalized()
	return dir * (config.planet_radius + _noise.height_at(dir))


## Distance from the planet centre to the displaced surface at a direction.
func get_surface_radius(direction: Vector3) -> float:
	return get_surface_point(direction).length()


## Re-centres streaming on a global-space point. Used on spawn and immediately
## after teleports; normal movement streams from the `players` group.
func refresh_chunks(viewer_global_position: Vector3, force: bool = true) -> void:
	if chunk_manager != null:
		chunk_manager.update_streaming(viewer_global_position, force)
	if content_manager != null:
		content_manager.update_streaming(viewer_global_position, force)


## Environmental sample at a direction: height, elevation, temperature,
## moisture, biome and biome id. Returns an empty dictionary without a config.
func get_environment_at(direction: Vector3) -> Dictionary:
	if config == null:
		return {}
	if _biome_map == null:
		_biome_map = PlanetBiomeMap.new(config, biome_set, _noise)
	return _biome_map.sample(direction)


## Selected biome at a direction, or null when no valid biome set is assigned.
func get_biome_at(direction: Vector3) -> PlanetBiome:
	var sample := get_environment_at(direction)
	return sample.get("biome") as PlanetBiome


## Stable spawn-rule payload for the biome at a direction.
func get_spawn_rules_at(direction: Vector3) -> Dictionary:
	var sample := get_environment_at(direction)
	var biome := sample.get("biome") as PlanetBiome
	return biome.spawn_rules() if biome != null else {}


## Material generated for a biome id, or null when no such palette exists.
func get_biome_material(biome_id: StringName) -> Material:
	return _biome_materials.get(biome_id) as Material


## Hash of geometry plus biome selection and spawn rules, suitable for saves.
func world_fingerprint() -> String:
	if config == null:
		return ""
	var text := config.fingerprint()
	if biome_set != null:
		text += ":" + biome_set.fingerprint()
	if content_set != null:
		text += ":" + content_set.fingerprint()
	return text.md5_text()


## Persistence ----------------------------------------------------------------

## Saves the entire planet state to a dictionary suitable for JSON/Resources.
func save_world_state() -> Dictionary:
	var state: Dictionary = {
		"generation_version": config.generation_version if config != null else 0,
		"world_fingerprint": world_fingerprint(),
		"content": {},
	}
	if content_manager != null:
		state["content"] = content_manager.get_mutable_state()
	return state


## Restores the planet from a saved state dictionary.
## Returns true if the state was compatible and applied.
func load_world_state(state: Dictionary) -> bool:
	if state == null or state.is_empty():
		return false
	var saved_fp: String = state.get("world_fingerprint", "")
	if saved_fp != world_fingerprint():
		print("PlanetBody: world fingerprint mismatch, cannot restore content state")
		return false
	if content_manager != null and state.has("content"):
		content_manager.apply_mutable_state(state["content"])
	return true


func _make_material() -> Material:
	return _get_fallback_palette().create_material(config, global_position)


func _make_biome_materials() -> Dictionary:
	var result := {}
	if biome_set == null or not biome_set.is_valid():
		return result
	for biome in biome_set.sorted_biomes():
		var palette := biome.terrain_material
		if palette == null:
			palette = _get_fallback_palette()
		result[biome.id] = palette.create_material(config, global_position)
	return result


func _get_fallback_palette() -> PlanetTerrainMaterial:
	if terrain_material != null:
		return terrain_material
	return PlanetTerrainMaterial.new()
