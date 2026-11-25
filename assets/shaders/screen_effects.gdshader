shader_type canvas_item;
// Full-screen damage effects drawn over the game (not over the menus): the orange BURN of the hot floor
// (a flickering orange glow from the screen edges, stronger the hotter you are) and the red HURT flash of a hit.
uniform float burn : hint_range(0.0, 1.0) = 0.0;
uniform float hurt : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	vec2 p = UV - vec2(0.5);
	float d = length(p * vec2(1.0, 0.8));
	float edge = smoothstep(0.1, 0.72, d);
	float flicker = 0.8 + 0.2 * sin(TIME * 13.0 + p.x * 11.0) * sin(TIME * 8.0 + p.y * 9.0);
	float a_burn = burn * (0.12 + 0.62 * edge) * flicker;
	float a_hurt = hurt * (0.12 + 0.75 * edge);
	vec3 burn_color = vec3(1.0, 0.36, 0.04);
	vec3 hurt_color = vec3(0.75, 0.0, 0.0);
	float a = clamp(a_burn + a_hurt, 0.0, 0.95);
	vec3 color = (burn_color * a_burn + hurt_color * a_hurt) / max(a_burn + a_hurt, 0.0001);
	COLOR = vec4(color, a);
}
