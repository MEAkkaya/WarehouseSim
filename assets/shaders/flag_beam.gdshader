shader_type spatial;
// The beam of an important navigation flag (FlagBeacon): a soft column of light. It gets WIDER with the distance, so it is still a clear
// line from the other end of the town, ignores the fog, and is gone when you stand inside it (back faces are skipped).
render_mode unshaded, blend_mix, cull_back, depth_draw_never, shadows_disabled, fog_disabled;
uniform vec4 tint : source_color = vec4(1.0, 0.62, 0.15, 1.0);
uniform float strength = 0.9;
uniform float widen = 0.013;       // how much of the distance is added to the width
varying float up;                  // 0 at the foot, 1 at the top

void vertex() {
	up = 1.0 - UV.y;
	float away = distance(NODE_POSITION_WORLD.xz, CAMERA_POSITION_WORLD.xz);
	VERTEX.xz *= max(1.0, away * widen / 0.35);
}

void fragment() {
	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float soft = smoothstep(0.0, 0.8, facing);
	float top = 1.0 - smoothstep(0.5, 1.0, up);
	vec3 deep = tint.rgb * tint.rgb;      // (the picture is toned down afterwards: a deeper colour stays a colour)
	ALBEDO = mix(deep, tint.rgb * 1.6, pow(facing, 6.0));
	ALPHA = strength * soft * top;
}
