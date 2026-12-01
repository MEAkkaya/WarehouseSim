shader_type spatial;
// Industrial wall / ceiling from world coordinates: a glossy dark-teal dado with a yellow safety stripe, galvanised corrugated iron
// above it (the corrugated iron textures: diffuse, ARM, normal) with vertical panel seams and a horizontal seam, a dark band under the
// roof, scuffs near the floor and grime streaks. Ceilings (faces looking down) are corrugated iron too. Works on any axis-aligned
// CSG box. With `use_iron` = 0 it falls back to the plain painted look.

uniform sampler2D iron_diff : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D iron_arm : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D iron_nor : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float use_iron : hint_range(0.0, 1.0) = 1.0;
uniform float iron_size = 1.0;               // metres covered by one repeat (1 m = a 76 mm sheet pitch)
uniform vec3 iron_tint : source_color = vec3(1.18, 1.12, 1.04);
uniform float iron_normal_strength = 1.0;
uniform float iron_metal = 0.55;             // how metallic the iron looks (the ARM map says ~1: too mirror-like in a room)

uniform vec3 dado_color : source_color = vec3(0.10, 0.27, 0.33);
uniform vec3 stripe_color : source_color = vec3(0.92, 0.72, 0.08);
uniform vec3 upper_color : source_color = vec3(0.80, 0.81, 0.79);
uniform vec3 band_color : source_color = vec3(0.28, 0.31, 0.35);
uniform vec3 ceiling_color : source_color = vec3(0.56, 0.58, 0.61);
uniform float dado_height = 1.8;
uniform float low_ceiling = 8.5;             // the entrance hall and office (x < 10.05)
uniform float high_ceiling = 13.0;           // the warehouse
uniform float panel_width = 2.4;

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

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 n = world_normal;
	float along = abs(n.x) > abs(n.z) ? world_pos.z : world_pos.x;
	float y = world_pos.y;
	vec3 col;
	float rough = 0.6;
	float metal = 0.0;
	float ao = 1.0;
	bool iron_surface = false;
	vec2 iron_uv = vec2(0.0);
	vec3 tangent = vec3(1, 0, 0);
	vec3 bitangent = vec3(0, 1, 0);

	if (n.y < -0.6) {
		// the underside of the roof: corrugated iron (ribs along z)
		iron_surface = true;
		iron_uv = world_pos.xz / iron_size;
		tangent = vec3(1, 0, 0);
		bitangent = vec3(0, 0, 1);
		col = ceiling_color * (0.9 + 0.2 * vnoise(world_pos.xz * 0.4));
		rough = 0.75;
	} else if (n.y > 0.6) {
		col = upper_color * 0.8;
		rough = 0.8;
	} else {
		float grime = vnoise(vec2(along * 2.5, y * 0.35)) * smoothstep(8.5, 2.0, y);
		if (y < dado_height) {
			col = dado_color;
			rough = 0.32;
			float scuff = vnoise(vec2(along * 3.0, y * 5.0));
			col *= mix(1.0, 0.65, smoothstep(0.35, 0.0, y) * 0.9);
			col = mix(col, col * 0.6, smoothstep(0.6, 0.9, scuff) * smoothstep(1.0, 0.1, y));
		} else if (y < dado_height + 0.14) {
			col = stripe_color;
			rough = 0.4;
		} else if (y > (world_pos.x < 10.05 ? low_ceiling : high_ceiling) - 1.2) {
			col = band_color;
			rough = 0.55;
		} else {
			iron_surface = true;
			tangent = normalize(cross(vec3(0, 1, 0), n));
			bitangent = vec3(0, 1, 0);
			iron_uv = vec2(dot(world_pos, tangent), -world_pos.y) / iron_size;
			col = upper_color;
			float seam_v = 1.0 - smoothstep(0.012, 0.028, abs(fract(along / panel_width + 0.5) - 0.5) * panel_width);
			float seam_h = 1.0 - smoothstep(0.012, 0.028, abs(y - 4.6));
			col = mix(col, col * 0.55, max(seam_v, seam_h));
			col *= 1.0 - 0.18 * grime;
			col *= 0.96 + 0.04 * sin(along * 17.0);
		}
		col *= 1.0 - 0.1 * grime;
	}

	if (iron_surface && use_iron > 0.01) {
		vec3 iron = texture(iron_diff, iron_uv).rgb * (n.y < -0.6 ? vec3(0.9, 0.95, 1.0) : iron_tint);
		vec3 arm = texture(iron_arm, iron_uv).rgb;
		// keep the seams, the grime and the large-scale shading of the painted version on top of the iron
		float shade = dot(col, vec3(0.333)) / max(dot(upper_color, vec3(0.333)), 0.001);
		if (n.y < -0.6) {
			shade = dot(col, vec3(0.333)) / max(dot(ceiling_color, vec3(0.333)), 0.001);
		}
		col = mix(col, iron * shade, use_iron);
		rough = mix(rough, clamp(arm.g, 0.2, 1.0), use_iron);
		metal = arm.b * iron_metal * use_iron;
		ao = mix(1.0, arm.r, use_iron);
		vec3 nt = texture(iron_nor, iron_uv).xyz * 2.0 - 1.0;
		nt.xy *= iron_normal_strength;
		vec3 nw = normalize(tangent * nt.x + bitangent * nt.y + n * nt.z);
		NORMAL = normalize((VIEW_MATRIX * vec4(nw, 0.0)).xyz);
	}
	ALBEDO = col;
	ROUGHNESS = rough;
	METALLIC = metal;
	AO = ao;
	AO_LIGHT_AFFECT = 0.5;
	SPECULAR = 0.5;
}
