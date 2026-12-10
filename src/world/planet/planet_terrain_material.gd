## Palette and tuning for the procedural terrain shader.
##
## The shader blends lowland, mid, highland and exposed-rock colours from the
## radial height and local slope. Assign a resource to `PlanetBody` to tune the
## planet look without touching geometry. See docs/PLANET.md.
class_name PlanetTerrainMaterial
extends Resource

const TERRAIN_SHADER: Shader = preload("res://src/world/planet/planet_terrain.gdshader")

@export var shader: Shader = TERRAIN_SHADER
@export var low_color: Color = Color(0.13, 0.16, 0.12)
@export var mid_color: Color = Color(0.24, 0.29, 0.18)
@export var high_color: Color = Color(0.46, 0.46, 0.42)
@export var rock_color: Color = Color(0.29, 0.26, 0.23)
@export_range(0.0, 1.0, 0.01) var rock_slope_start: float = 0.25
@export_range(0.0, 1.0, 0.01) var rock_slope_end: float = 0.65


## Stable hash of the palette and slope tuning.
func fingerprint() -> String:
	var text := ""
	for part in [
		low_color,
		mid_color,
		high_color,
		rock_color,
		rock_slope_start,
		rock_slope_end,
	]:
		text += str(part) + ":"
	return text.md5_text()


func create_material(config: PlanetConfig, planet_center: Vector3) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = shader if shader != null else TERRAIN_SHADER
	material.set_shader_parameter("low_color", low_color)
	material.set_shader_parameter("mid_color", mid_color)
	material.set_shader_parameter("high_color", high_color)
	material.set_shader_parameter("rock_color", rock_color)
	material.set_shader_parameter("planet_center", planet_center)
	material.set_shader_parameter("base_radius", config.planet_radius)
	material.set_shader_parameter("height_range", config.terrain_amplitude)
	material.set_shader_parameter("rock_slope_start", rock_slope_start)
	material.set_shader_parameter("rock_slope_end", rock_slope_end)
	return material
