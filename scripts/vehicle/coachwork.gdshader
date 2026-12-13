shader_type spatial;

uniform bool motion = true;

// One opaque surface. The last byte in the workshop palette specifies the
// finish, with 00 for lit glass, 80 for metal and ff for paint or fabric.
void vertex() {
	// UV stores the hinge in body space. Only the floats (rod tips)
	// and the rotor spokes (centred on the car) have a non-zero pivot.
	if (motion && UV.y > 0.0) {
		float angle = UV.x == 0.0 ? TIME * 0.85 : 0.17 * sin(TIME * 2.0 + UV.x);
		float c = cos(angle);
		float s = sin(angle);
		mat2 turn = mat2(vec2(c, s), vec2(-s, c));
		VERTEX.xy = UV + turn * (VERTEX.xy - UV);
		NORMAL.xy = turn * NORMAL.xy;
	}
	if (!OUTPUT_IS_SRGB) {
		COLOR.rgb = pow(COLOR.rgb, vec3(2.2));
	}
}

void fragment() {
	float metal = 1.0 - abs(2.0 * COLOR.a - 1.0);
	ALBEDO = COLOR.rgb * (0.88 - 0.08 * metal);
	METALLIC = 0.68 * metal;
	ROUGHNESS = 0.57 - 0.30 * metal;
	EMISSION = COLOR.rgb * (0.05 + 1.25 * max(0.0, 1.0 - 2.0 * COLOR.a));
}
