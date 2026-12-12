shader_type spatial;
render_mode specular_schlick_ggx;

// One draw per sector. Vertex alpha distinguishes lit glass, siding, and painted steel.
uniform sampler2D patina : repeat_enable, filter_linear_mipmap;
varying vec3 pos;
varying vec3 piece;
varying vec3 pigment;
varying float finish;

void vertex() {
	pos = (MODEL_MATRIX * vec4(VERTEX, 1.)).xyz;
	piece = VERTEX * vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	pigment = OUTPUT_IS_SRGB ? COLOR.rgb : pow(COLOR.rgb, vec3(2.2));
	finish = COLOR.a;
}

void fragment() {
	vec2 coord = vec2(pos.x + pos.z * 0.64, pos.y + pos.z * 0.23);
	vec2 dirt = texture(patina, coord * vec2(0.23, 0.1)).rg;
	float base = smoothstep(-0.5, 4., pos.y);
	float wear = mix(0.66, 1.0, base) * (0.52 + 1.2 * dirt.r);
	if (finish < 0.25) {
		// Mill-scale corrugation. Fade at subpixel sizes on the opposite side of the ring.
		float phase = (piece.x + piece.z) * 15.0;
		float ridge = smoothstep(-0.55, 0.05, sin(phase));
		wear *= mix(0.92, 0.68 + 0.32 * ridge, 1.0 - smoothstep(0.6, 3.0, fwidth(phase)));
		wear *= 0.82 + 0.18 * smoothstep(0.12, 1.1, abs(piece.y));
	}
	float lamp = step(0.3, finish) - step(0.7, finish);
	ALBEDO = pigment * wear;
	METALLIC = 0.31;
	ROUGHNESS = 0.57 + 0.33 * dirt.g;
	EMISSION = pigment * lamp * 2.4;
}
