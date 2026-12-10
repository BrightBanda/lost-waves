shader_type spatial;

// Elevation and slope based terrain palette. The mesh has no UVs, so height
// comes from the radial distance to the planet centre and rock comes from the
// angle between the surface normal and the radial direction.
uniform vec3 low_color : source_color = vec3(0.13, 0.16, 0.12);
uniform vec3 mid_color : source_color = vec3(0.24, 0.29, 0.18);
uniform vec3 high_color : source_color = vec3(0.46, 0.46, 0.42);
uniform vec3 rock_color : source_color = vec3(0.29, 0.26, 0.23);
uniform vec3 planet_center = vec3(0.0);
uniform float base_radius = 500.0;
uniform float height_range = 12.0;
uniform float rock_slope_start = 0.25;
uniform float rock_slope_end = 0.65;

varying vec3 world_position;
varying vec3 world_normal;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 radial = world_position - planet_center;
	float height = (length(radial) - base_radius) / max(height_range, 0.001);
	float h = clamp(height, -1.0, 1.0);

	vec3 albedo = mix(low_color, mid_color, smoothstep(-0.45, 0.15, h));
	albedo = mix(albedo, high_color, smoothstep(0.20, 0.75, h));

	float up_dot = dot(normalize(world_normal), normalize(radial));
	float slope = 1.0 - clamp(up_dot, 0.0, 1.0);
	albedo = mix(albedo, rock_color, smoothstep(rock_slope_start, rock_slope_end, slope));

	ALBEDO = albedo;
	ROUGHNESS = 0.92;
	METALLIC = 0.0;
}
