shader_type spatial;
render_mode cull_disabled;

// Alpha stores travel from the rigid attachment point instead of transparency.
varying float backlight;
void vertex() {
	vec3 p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float wind = sin(p.x*1.21 + p.z*0.65 - TIME*2.3) * 0.10 + sin(p.x*0.28 - TIME*1.57)*0.21;
	VERTEX.y += COLOR.a * wind;
	VERTEX.x += COLOR.a * 0.38 * wind;
	backlight = COLOR.a;
}

void fragment() {
	vec3 dye = COLOR.rgb;
	if (!OUTPUT_IS_SRGB) { dye = pow(dye, vec3(2.2)); }
	ALBEDO = dye;
	EMISSION = dye * (0.04+0.18*backlight);
	ROUGHNESS = 0.81;
}
