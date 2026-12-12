shader_type spatial;

// Vertex colours on the modular scenery carry the paint. Project the grain in metres:
// tall buildings and fine trim can share one draw without stretching the texture.
// The concrete is a scalar wear mask, kept in the same range on both renderers.
uniform sampler2D pavement : repeat_enable, filter_linear_mipmap_anisotropic;
varying vec2 surface;
varying float altitude;

void vertex() {
	vec3 p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 n = abs(normalize(mat3(MODEL_MATRIX) * NORMAL));
	surface = n.y > 0.6 ? p.xz : vec2(n.x > n.z ? p.z : p.x, p.y);
	altitude = p.y;
}

void fragment() {
	vec3 tint = COLOR.rgb;
	if (!OUTPUT_IS_SRGB) {
		tint = pow(tint, vec3(2.2));
	}
	float noise = texture(pavement, surface / 6.0).r;
	float dirt = mix(0.4,1.0,smoothstep(0.0, 1.5, altitude));
	ALBEDO = tint * (0.52 + noise * 1.12) * dirt;
	ROUGHNESS = 0.46 + noise * 0.4;
	METALLIC = 0.16;
}
