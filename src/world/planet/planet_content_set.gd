## Bundle of planet landmark, resource and decoration definitions plus streaming
## tuning. Assign one to `PlanetBody.content_set` to populate the planet.
##
## See docs/PLANET.md.
class_name PlanetContentSet
extends Resource

@export var landmarks: Array[PlanetLandmarkDefinition] = []
@export var resources: Array[PlanetResourceSpawnDefinition] = []
@export var decor: Array[PlanetDecorDefinition] = []

@export_group("Spawn area")
## Extra landmark placed near the player spawn so the first view is populated.
@export var spawn_landmark: PlanetLandmarkDefinition
## Direction of the start area. The prototype spawns the player at `Vector3.UP`.
@export var spawn_direction: Vector3 = Vector3.UP
## Surface distance from the spawn point to the start landmark, in metres.
@export var spawn_landmark_distance: float = 55.0
## Decor is kept out of this radius around the spawn point, in metres.
@export var spawn_clear_radius: float = 8.0
## Extra deposits of each resource definition near the spawn.
@export_range(0, 8, 1) var spawn_resource_count: int = 2
@export var spawn_resource_radius_min: float = 25.0
@export var spawn_resource_radius_max: float = 110.0

@export_group("Streaming")
## Landmarks stay loaded within this chord distance, in metres.
@export var landmark_load_radius: float = 650.0
## Resource deposits stay loaded within this chord distance, in metres.
@export var resource_load_radius: float = 320.0
@export var decor_per_chunk_min: int = 3
@export var decor_per_chunk_max: int = 6
@export var decor_min_spacing: float = 2.0
## Full-detail decor is drawn inside this radius, in metres.
@export var decor_near_distance: float = 240.0
## Every Nth decoration is kept in the cheaper far batch.
@export_range(2, 8, 1) var decor_far_stride: int = 2


func is_valid() -> bool:
	for landmark in landmarks:
		if landmark == null or not landmark.is_valid():
			return false
	for resource in resources:
		if resource == null or not resource.is_valid():
			return false
	for decoration in decor:
		if decoration == null or not decoration.is_valid():
			return false
	if spawn_landmark != null and not spawn_landmark.is_valid():
		return false
	if (
		spawn_direction.length_squared() < 0.000001
		or spawn_landmark_distance < 0.0
		or spawn_clear_radius < 0.0
		or spawn_resource_count < 0
		or spawn_resource_radius_min < 0.0
		or spawn_resource_radius_min > spawn_resource_radius_max
		or landmark_load_radius < 0.0
		or resource_load_radius < 0.0
		or decor_per_chunk_min < 0
		or decor_per_chunk_max < decor_per_chunk_min
		or decor_min_spacing < 0.0
		or decor_near_distance < 0.0
		or decor_far_stride < 2
	):
		return false
	return (
		not landmarks.is_empty()
		or not resources.is_empty()
		or not decor.is_empty()
	)


func fingerprint() -> String:
	var text := "spawn:"
	text += spawn_landmark.fingerprint() if spawn_landmark != null else "none"
	text += ":%s:%s:%s:%s:%s:%s:%s:%s:%s:%s:%s|" % [
		spawn_direction,
		spawn_landmark_distance,
		spawn_clear_radius,
		spawn_resource_count,
		spawn_resource_radius_min,
		spawn_resource_radius_max,
		landmark_load_radius,
		resource_load_radius,
		decor_min_spacing,
		decor_near_distance,
		decor_far_stride,
	]
	for landmark in landmarks:
		if landmark != null:
			text += landmark.fingerprint() + "|"
		else:
			text += "none|"
	for resource in resources:
		if resource != null:
			text += resource.fingerprint() + "|"
		else:
			text += "none|"
	for decoration in decor:
		if decoration != null:
			text += decoration.fingerprint() + "|"
		else:
			text += "none|"
	return text.md5_text()
