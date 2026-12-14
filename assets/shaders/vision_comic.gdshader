shader_type canvas_item;
// Comic book eyes: flat bands of light, strong colours and black ink along the edges.
// For VisionEffect (it reads the screen). Put the material in an item's "view_effect".

uniform sampler2D screen_texture : hint_screen_texture, filter_linear, repeat_disable;
/** How many bands of light there are. */
uniform float bands : hint_range(2.0, 12.0) = 6.0;
uniform float saturation : hint_range(0.0, 3.0) = 1.5;
/** Width of the ink lines, in pixels of a 720p screen. */
uniform float line_width : hint_range(0.5, 4.0) = 1.4;
/** How different two neighbours must be to get a line. */
uniform float edge_threshold : hint_range(0.01, 1.0) = 0.075;
uniform vec3 ink : source_color = vec3(0.04, 0.02, 0.06);

float shade(vec2 uv) {
	return sqrt(dot(textureLod(screen_texture, uv, 0.0).rgb, vec3(0.299, 0.587, 0.114)));
}

void fragment() {
	vec2 step_uv = SCREEN_PIXEL_SIZE * line_width * max(1.0, 1.0 / SCREEN_PIXEL_SIZE.y / 720.0);
	float tl = shade(SCREEN_UV + step_uv * vec2(-1.0, -1.0));
	float t = shade(SCREEN_UV + step_uv * vec2(0.0, -1.0));
	float tr = shade(SCREEN_UV + step_uv * vec2(1.0, -1.0));
	float l = shade(SCREEN_UV + step_uv * vec2(-1.0, 0.0));
	float r = shade(SCREEN_UV + step_uv * vec2(1.0, 0.0));
	float bl = shade(SCREEN_UV + step_uv * vec2(-1.0, 1.0));
	float b = shade(SCREEN_UV + step_uv * vec2(0.0, 1.0));
	float br = shade(SCREEN_UV + step_uv * vec2(1.0, 1.0));
	vec2 gradient = vec2(tr + 2.0 * r + br - tl - 2.0 * l - bl, bl + 2.0 * b + br - tl - 2.0 * t - tr);
	float edge = smoothstep(edge_threshold, edge_threshold * 2.2, length(gradient) * 0.25);

	// (the flat colour is a little blurred, or the grain of the asphalt and the grass turns into speckles)
	vec2 soft = step_uv * 1.5;
	vec3 color = textureLod(screen_texture, SCREEN_UV, 0.0).rgb * 2.0;
	color += textureLod(screen_texture, SCREEN_UV + soft * vec2(1.0, 0.5), 0.0).rgb;
	color += textureLod(screen_texture, SCREEN_UV + soft * vec2(-0.5, 1.0), 0.0).rgb;
	color += textureLod(screen_texture, SCREEN_UV + soft * vec2(-1.0, -0.5), 0.0).rgb;
	color += textureLod(screen_texture, SCREEN_UV + soft * vec2(0.5, -1.0), 0.0).rgb;
	color /= 6.0;
	float light = sqrt(dot(color, vec3(0.299, 0.587, 0.114)));
	float banded = (floor(light * bands) + 0.5) / bands;
	float scale = (banded * banded) / max(light * light, 0.0001);
	color *= scale;
	float grey = dot(color, vec3(0.299, 0.587, 0.114));
	color = clamp(mix(vec3(grey), color, saturation), 0.0, 1.0);
	COLOR = vec4(mix(color, ink, edge), 1.0);
}
