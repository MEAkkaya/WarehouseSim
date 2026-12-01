shader_type spatial;
// Yellow / black safety stripes, diagonal, from world coordinates (so it fits any shape: a floor hatch, a bollard, a column guard).
uniform vec3 yellow : source_color = vec3(0.96, 0.76, 0.04);
uniform vec3 black : source_color = vec3(0.06, 0.06, 0.07);
uniform float stripe_width = 0.22;
uniform float roughness_value = 0.35;
varying vec3 world_pos;
void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	float t = fract((world_pos.x + world_pos.y * 1.3 + world_pos.z) / (stripe_width * 2.0));
	float s = smoothstep(0.47, 0.5, t) - smoothstep(0.97, 1.0, t);
	ALBEDO = mix(yellow, black, step(0.5, t));
	ROUGHNESS = roughness_value;
	SPECULAR = 0.5;
}
