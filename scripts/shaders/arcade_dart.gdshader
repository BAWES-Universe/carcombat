shader_type spatial;
render_mode cull_disabled, unshaded;

// Read the swept vanes from the chase view as well as broadside. Keep the
// connection to the trail fixed. Limit perspective compensation at both ends.
void vertex() {
	float pixel = -2.0 * MODELVIEW_MATRIX[3].z / (PROJECTION_MATRIX[1][1] * VIEWPORT_SIZE.y);
	float width = clamp(13.0 * pixel / length(MODEL_MATRIX[0].xyz), 0.82, 2.0);
	VERTEX.xy *= width;
	VERTEX.z = 0.57 + (VERTEX.z - 0.57) * mix(1.0, width, 0.52);
}

void fragment() {
	float light = 0.72 + 0.41 * abs(dot(NORMAL, vec3(0.24,0.86,0.45)));
	vec3 metal = COLOR.rgb * light;
	ALBEDO = OUTPUT_IS_SRGB ? metal : metal * metal;
}
