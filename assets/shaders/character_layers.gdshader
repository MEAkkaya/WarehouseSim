shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_disabled;
// A person's skin and clothes: the layers of ONE shared UV atlas (256x256, see assets/textures/character/) painted over each
// other in the order below. Each layer is a texture with alpha (what it does not cover shows the layer under it) and a tint
// colour that is multiplied into it. One material per look (CharacterMaterials), every body mesh of the person uses it.
// Nearest filtering: the textures are pixel art.

uniform sampler2D tex_skin : source_color, filter_nearest, repeat_disable;
uniform sampler2D tex_face : source_color, filter_nearest, repeat_disable;
uniform sampler2D tex_hair : source_color, filter_nearest, repeat_disable;
uniform sampler2D tex_pants : source_color, filter_nearest, repeat_disable;
uniform sampler2D tex_shoes : source_color, filter_nearest, repeat_disable;
uniform sampler2D tex_shirt : source_color, filter_nearest, repeat_disable;

uniform vec4 tint_skin : source_color = vec4(1.0);
uniform vec4 tint_face : source_color = vec4(1.0);
uniform vec4 tint_hair : source_color = vec4(1.0);
uniform vec4 tint_pants : source_color = vec4(1.0);
uniform vec4 tint_shoes : source_color = vec4(1.0);
uniform vec4 tint_shirt : source_color = vec4(1.0);

// How rough the cloth and skin are (they are matt).
uniform float roughness : hint_range(0.0, 1.0) = 0.92;

vec3 layer(vec3 below, sampler2D tex, vec4 tint, vec2 uv) {
	vec4 c = texture(tex, uv);
	return mix(below, c.rgb * tint.rgb, c.a * tint.a);
}

void fragment() {
	vec4 base = texture(tex_skin, UV);
	vec3 colour = base.rgb * tint_skin.rgb;
	colour = layer(colour, tex_face, tint_face, UV);
	colour = layer(colour, tex_hair, tint_hair, UV);
	colour = layer(colour, tex_pants, tint_pants, UV);
	colour = layer(colour, tex_shoes, tint_shoes, UV);
	colour = layer(colour, tex_shirt, tint_shirt, UV);
	ALBEDO = colour;
	ROUGHNESS = roughness;
}
