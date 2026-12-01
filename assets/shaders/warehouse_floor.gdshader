shader_type spatial;
// The warehouse floor, drawn from world coordinates (no UVs): polished stone slabs from the marble textures (diffuse, ARM = ambient
// occlusion / roughness / metallic, normal), with large soft mottling over the repeats so the tiling does not show, and a glossy
// clear coat so the lamps show up as bright blobs and reflections. With `use_marble` = 0 it falls back to the procedural polished
// concrete (mottling, saw-cut joints every `joint_spacing` m).

uniform sampler2D marble_diff : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D marble_arm : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D marble_nor : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float use_marble : hint_range(0.0, 1.0) = 1.0;
uniform float marble_size = 6.0;           // metres covered by one repeat of the texture
uniform vec3 marble_tint : source_color = vec3(0.92, 0.9, 0.9);
uniform float normal_strength = 1.0;
uniform float polish = 0.4;                // multiplies the ARM roughness (lower = more mirror-like)

uniform vec3 base_color : source_color = vec3(0.50, 0.51, 0.53);
uniform vec3 dark_color : source_color = vec3(0.34, 0.35, 0.37);
uniform float joint_spacing = 4.0;
uniform float joint_width = 0.035;
uniform float gloss = 0.16;       // roughness of the polished concrete
uniform float matte = 0.5;        // roughness of the worn parts
uniform float clearcoat_amount = 0.6;

varying vec3 world_pos;
varying vec3 world_normal;

float hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += a * vnoise(p);
		p *= 2.03;
		a *= 0.5;
	}
	return v;
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec2 p = world_pos.xz;
	float large = fbm(p * 0.18);
	float medium = fbm(p * 0.9 + 17.0);
	float fine = hash(floor(p * 90.0));
	float wear = smoothstep(0.35, 0.75, fbm(p * 0.35 + 5.0));

	// procedural polished concrete
	float mottle = mix(0.8, 1.15, large) * mix(0.96, 1.04, medium);
	vec3 concrete = mix(dark_color, base_color, smoothstep(0.2, 0.8, large)) * mottle * mix(0.97, 1.03, fine);
	vec2 cell = p / joint_spacing;
	cell.x += mod(floor(cell.y), 2.0) * 0.5;
	vec2 d = abs(fract(cell) - 0.5);
	vec2 dist = (0.5 - d) * joint_spacing;
	float joint = 1.0 - smoothstep(joint_width * 0.5, joint_width, min(dist.x, dist.y));
	concrete = mix(concrete, concrete * 0.45, joint);
	float concrete_rough = mix(gloss, matte, wear) + fine * 0.04 + joint * 0.5;

	// the marble slabs; the soft mottling hides that the texture repeats every `marble_size` metres
	vec2 uv = p / marble_size;
	vec3 stone = texture(marble_diff, uv).rgb * marble_tint;
	vec3 arm = texture(marble_arm, uv).rgb;
	float variation = mix(0.86, 1.1, large) * mix(0.95, 1.05, medium);
	stone *= variation;
	float stone_rough = clamp(arm.g * polish + wear * 0.22 + fine * 0.02, 0.05, 1.0);

	ALBEDO = mix(concrete, stone, use_marble);
	ROUGHNESS = mix(concrete_rough, stone_rough, use_marble);
	METALLIC = 0.0;
	SPECULAR = 0.75;
	CLEARCOAT = clearcoat_amount * (1.0 - wear * 0.8);
	CLEARCOAT_ROUGHNESS = 0.08;
	AO = mix(1.0, arm.r, use_marble);
	AO_LIGHT_AFFECT = 0.5;
	// the normal map (the floor is flat: tangent = world +X, bitangent = world +Z, image up = world -Z)
	if (use_marble > 0.5 && world_normal.y > 0.9) {
		vec3 nt = texture(marble_nor, uv).xyz * 2.0 - 1.0;
		nt.xy *= normal_strength;
		vec3 nw = normalize(vec3(nt.x, nt.z, -nt.y));
		NORMAL = normalize((VIEW_MATRIX * vec4(nw, 0.0)).xyz);
	}
}
