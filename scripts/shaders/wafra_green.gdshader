shader_type spatial;
render_mode cull_disabled;

varying float distance_m;

void vertex() {
	vec3 world = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz;
	distance_m = length(world - CAMERA_POSITION_WORLD);
	// Local gusts, anchored at the date bunches and the roots.
	if (UV.y > 0.0 && distance_m < 120.0) {
		float gust = sin(dot(world.xz,vec2(0.41,0.18)) + TIME * 1.9);
		VERTEX.x += UV.y * (0.14 + 0.12 * gust);
		VERTEX.y += UV.y * gust * 0.13;
	}
}

void fragment() {
	vec3 albedo = COLOR.rgb;
	// Cut the near leaves into pinnae. Reduce to a solid blade beyond the
	// palm's shadow range to avoid shimmer at the end of the highway.
	if (UV.y > 0.0) {
		float rib = abs(UV.x);
		float tooth = fract(UV.y * 26.0 - rib * 0.68);
		float detail = 1.0 - smoothstep(34.0,92.0,distance_m);
		if (rib > 0.09 && tooth < detail * (0.15 + 0.33 * rib)) {
			discard;
		}
		albedo *= 1.0 + detail * (tooth - 0.5) * 0.3;
		albedo *= mix(1.29,0.87,smoothstep(0.04,0.17,rib));
	} else {
		albedo *= 0.82 + 0.18 * sin(UV.x * 82.0);
	}
	if (!OUTPUT_IS_SRGB) {
		albedo = pow(max(albedo, vec3(0.0)),vec3(2.2));
	}
	ALBEDO = albedo;
	ROUGHNESS = 0.91;
}
