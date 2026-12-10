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
## Optional terrain palette. Falls back to built-in defaults when empty.
@export var terrain_material: PlanetTerrainMaterial

@onready var chunk_manager: PlanetChunkManager = $PlanetChunkManager

var _noise: PlanetTerrainNoise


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
	chunk_manager.configure(config, _make_material(), collision_enabled)

	var anchor := to_global(get_surface_point(Vector3.UP))
	chunk_manager.update_streaming(anchor, true)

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


func _make_material() -> Material:
	var palette := terrain_material
	if palette == null:
		palette = PlanetTerrainMaterial.new()
	return palette.create_material(config, global_position)
