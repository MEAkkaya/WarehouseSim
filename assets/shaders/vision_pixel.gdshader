shader_type canvas_item;
// Old video game eyes: the world in big blocks and few colours, with a dither where one colour turns into the next.
// For VisionEffect (it reads the screen). Put the material in an item's "view_effect".

uniform sampler2D screen_texture : hint_screen_texture, filter_nearest, repeat_disable;
/** Size of one block, in pixels of a 720p screen. */
uniform float block : hint_range(1.0, 16.0) = 5.0;
/** Steps per colour channel: lower = fewer colours. */
uniform float levels : hint_range(2.0, 32.0) = 10.0;
/** How much of the dither pattern there is (0 = hard bands). */
uniform float dithering : hint_range(0.0, 1.0) = 0.6;

const float BAYER[16] = float[16](
	0.0, 8.0, 2.0, 10.0,
	12.0, 4.0, 14.0, 6.0,
	3.0, 11.0, 1.0, 9.0,
	15.0, 7.0, 13.0, 5.0);

void fragment() {
	vec2 resolution = 1.0 / SCREEN_PIXEL_SIZE;
	float size = max(1.0, round(block * resolution.y / 720.0));
	vec2 cell = floor(SCREEN_UV * resolution / size);
	vec3 color = textureLod(screen_texture, (cell + 0.5) * size / resolution, 0.0).rgb;
	int index = int(mod(cell.x, 4.0)) + int(mod(cell.y, 4.0)) * 4;
	float dither = ((BAYER[index] + 0.5) / 16.0 - 0.5) * dithering;
	// (stepped on the square root: more steps in the dark, so a night does not turn into one black block)
	vec3 stepped = floor(sqrt(color) * levels + dither + 0.5) / levels;
	COLOR = vec4(stepped * stepped, 1.0);
}
