shader_type spatial;
render_mode unshaded, cull_back;
// The glass of a mirror (scripts/props/mirror.gd): shows what the mirror's own camera sees through the pane, flipped
// horizontally (a mirror swaps left and right), a little darker and tinted, with the edges fading to dark like thick glass.
// The texture is small (about 300 px per metre): the game is PS2 style.

uniform sampler2D reflection_tex : source_color, filter_linear, repeat_disable;
// Slightly cool, like silvered glass.
uniform vec3 tint : source_color = vec3(0.86, 0.93, 0.96);
uniform float brightness = 0.86;
// How much the rim of the pane is darkened (0 = none) and how wide that rim is (fraction of the pane).
uniform float rim_darkening = 0.35;
uniform float rim_width = 0.06;

void fragment() {
	vec2 uv = vec2(1.0 - UV.x, UV.y);
	vec3 colour = texture(reflection_tex, uv).rgb * tint * brightness;
	vec2 edge = min(UV, vec2(1.0) - UV);
	float rim = 1.0 - smoothstep(0.0, rim_width, min(edge.x, edge.y));
	ALBEDO = colour * (1.0 - rim * rim_darkening);
}
