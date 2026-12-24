shader_type spatial;
// The ring on the ground under an important navigation flag: a still ring round the exact spot and a wave that runs out of it.
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform vec4 tint : source_color = vec4(1.0, 0.62, 0.15, 1.0);

float ring(float r, float at, float half_width) {
	return 1.0 - smoothstep(0.0, half_width, abs(r - at));
}

void fragment() {
	float r = length(UV - vec2(0.5)) * 2.0;
	float t = fract(TIME * 0.6);
	float glow = (1.0 - smoothstep(0.0, 0.55, r)) * 0.35;
	float shape = max(max(ring(r, 0.55, 0.09), glow), ring(r, 0.55 + 0.4 * t, 0.06) * (1.0 - t));
	ALBEDO = tint.rgb * tint.rgb * 1.3;
	ALPHA = clamp(shape, 0.0, 1.0) * 0.95;
}
