shader_type spatial;
render_mode skip_vertex_transform, cull_disabled, shadows_disabled;
// A far tree of the border forest (HillForest): one flat card with a picture of the pine on it,
// turned towards the camera around the vertical axis only, so it always looks like a tree seen
// from the side. Drawn as a MultiMesh; the instance transform gives its place, yaw and size.
// The picture is flat colour (a little shading baked in); the light comes from the world, with
// the normal pointing up, so the cards get dark in the evening like the 3D trees do.

uniform sampler2D card : source_color, filter_linear_mipmap, repeat_disable;
// 1 = the colour of the picture as it is, in full day light.
uniform float brightness : hint_range(0.2, 2.0) = 0.8;
uniform float alpha_cut : hint_range(0.0, 1.0) = 0.5;

void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	// the instance's scale (uniform), so a big tree gets a big card
	float s = length(MODEL_MATRIX[0].xyz);
	vec3 to_camera = INV_VIEW_MATRIX[3].xyz - origin;
	to_camera.y = 0.0;
	to_camera = normalize(to_camera + vec3(0.0001, 0.0, 0.0));
	vec3 right = cross(vec3(0.0, 1.0, 0.0), to_camera);
	vec3 world = origin + right * VERTEX.x * s + vec3(0.0, 1.0, 0.0) * VERTEX.y * s;
	VERTEX = (VIEW_MATRIX * vec4(world, 1.0)).xyz;
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	TANGENT = normalize((VIEW_MATRIX * vec4(right, 0.0)).xyz);
	BINORMAL = normalize(cross(NORMAL, TANGENT));
}

void fragment() {
	vec4 c = texture(card, UV);
	ALBEDO = c.rgb * brightness;
	ALPHA = c.a;
	ALPHA_SCISSOR_THRESHOLD = alpha_cut;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}
