shader_type canvas_item;
// A soft wide-angle bulge over the 3D view: the middle swells a little and the edges are squeezed in. The corners stay
// on the corners, so no black border shows. Drawn under the HUD (SkateFisheye).

uniform sampler2D screen : hint_screen_texture, filter_linear;
uniform float strength : hint_range(0.0, 0.5) = 0.0;

void fragment() {
	float aspect = SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x;
	vec2 p = (SCREEN_UV - 0.5) * vec2(aspect, 1.0);
	float corner = dot(vec2(aspect, 1.0) * 0.5, vec2(aspect, 1.0) * 0.5);
	vec2 bent = p * (1.0 + strength * dot(p, p) / corner) / (1.0 + strength);
	COLOR = vec4(texture(screen, bent / vec2(aspect, 1.0) + 0.5).rgb, 1.0);
}
