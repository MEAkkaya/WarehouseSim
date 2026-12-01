shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never;
// A fake shaft of daylight: an additive box / plane that is brightest at the top (UV.y = 0) and fades out downwards and at the
// sides. `strength` is driven by the time of day.
uniform vec3 tint : source_color = vec3(1.0, 0.93, 0.78);
uniform float strength = 0.12;
void fragment() {
	float down = pow(1.0 - UV.y, 1.5);
	float side = smoothstep(0.0, 0.35, UV.x) * smoothstep(1.0, 0.65, UV.x);
	ALBEDO = tint * strength * down * side;
}
