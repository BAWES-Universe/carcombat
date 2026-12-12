shader_type spatial;
render_mode blend_add, unshaded, depth_draw_never, cull_disabled, fog_disabled;

uniform float clock = 0.0;
varying float glow;

// One strip per spark. VERTEX is its burst centre, NORMAL the initial
// direction, UV2 the launch speed and delay. No per-particle scene objects.
void vertex() {
	float age = clock - UV2.y;
	float t = clamp(age - 0.24 * UV.y, 0., 1.6);
	vec3 vel = NORMAL * UV2.x;
	vec3 dir = vel * exp(-1.5 * t) - vec3(0., 10. * t, 0.);
	vec3 eye = INV_VIEW_MATRIX[3].xyz - VERTEX;
	vec3 side = normalize(cross(eye, dir));
	VERTEX += vel * (1. - exp(-1.5 * t)) / 1.5 - vec3(0., 5. * t * t, 0.);
	VERTEX += side * UV.x * mix(0.145, 0.03, UV.y);
	glow = smoothstep(0., 0.08, age) * (1. - smoothstep(0.45, 1.5, age));
}

void fragment() {
	float falloff = 1. - abs(UV.x);
	vec3 tint = OUTPUT_IS_SRGB ? COLOR.rgb : pow(COLOR.rgb, vec3(2.2));
	ALBEDO = (tint * 2.8 + vec3(0.16)) * falloff;
	ALPHA = glow * (1. - UV.y);
}
