shader_type spatial;

// Long rain streaks and rust at the welds. Horizontal UV wraps once around a vessel.
// The concrete is a scalar wear mask, kept in the same range on both renderers.
uniform sampler2D pavement : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D grain : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform bool tower;
varying vec3 world;

float band(float d, float w, float aa) {
	return 1.0 - smoothstep(w, w+aa, abs(d));
}

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float h = world.y;
	float side = UV.x * (tower ? 51.0 : 21.0);
	float aa = clamp(fwidth(h),0.01,0.16);
	float panel = abs(fract(side)-0.5);
	float streak = texture(pavement,vec2(side*0.85,h*0.029)).r;
	float wear = texture(pavement, vec2(side*0.36,h*0.192)).r;
	float joint = band(panel,0.013,clamp(fwidth(side),0.01,0.10));
	float bead = band(abs(fract(h*0.51)-0.5),0.021,aa*0.44);
	vec3 paint = vec3(0.76,0.76,0.71);
	if (tower) {
		paint *= 0.79+sin(side*6.2831853)*0.074;
		paint = mix(paint,vec3(0.67,0.19,0.07),band(h-35.,2.9,aa));
		paint = mix(paint,vec3(0.13,0.25,0.29),band(h-13.,2.9,aa));
	} else {
		paint = mix(paint, vec3(0.074,0.40,0.49),1.0-smoothstep(2.0,2.2,h));
		paint = mix(paint,vec3(0.13,0.18,0.20),band(h-7.15,1.25,aa));
		paint = mix(paint,vec3(1.0,0.45,0.035),band(h-5.75,0.11,aa));
	}
	float rust = 1.0-smoothstep(0.04,0.19,streak - joint*0.14 - bead*0.19);
	paint = mix(paint,vec3(0.42,0.20,0.12),0.7*rust);
	if (!OUTPUT_IS_SRGB) {
		paint = pow(paint,vec3(1.95));
	}
	float dirt = 0.32 + 0.68*smoothstep(0.,1.5,h);
	ALBEDO = paint*(0.28+wear*0.79+0.64*streak)*(1.0-0.38*joint)*(1.0-0.4*bead)*dirt;
	ROUGHNESS = 0.28 + wear * 0.48;
	METALLIC = tower ? 0.14 : 0.34;
	NORMAL_MAP = texture(grain, vec2(side*0.36,h*0.192)).rgb;
	NORMAL_MAP_DEPTH = 0.57;
}
