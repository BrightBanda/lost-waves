## Prototype spherical world for the planet-generation track.
##
## Places the existing player on the surface at the north pole so Phase 1 can be
## verified without changing the controller. Planetary gravity and local-up
## movement are Phase 2; see docs/PLANET.md.
extends Node3D

const SPAWN_DIRECTION := Vector3.UP
const SPAWN_LIFT := 0.15

@onready var planet: PlanetBody = $Planet
@onready var player: Player = $Player


func _ready() -> void:
	var up := SPAWN_DIRECTION.normalized()
	player.planet = planet
	player.global_position = planet.get_surface_point(up) + up * SPAWN_LIFT
	player.global_rotation = Vector3.ZERO
	player.velocity = Vector3.ZERO
	player.snap_to_surface()
	player.set_spawn_transform(player.global_transform)
	planet.refresh_chunks(player.global_position)
