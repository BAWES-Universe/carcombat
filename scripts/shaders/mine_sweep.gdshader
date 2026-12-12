shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never;

uniform float age = 0.0; // 1 at arming

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float radius = length(p);
	float angle = atan(p.y, p.x + 0.00001);
	float tick = smoothstep(0.56, 0.68, cos(12.0 * angle + 0.15));
	float band = smoothstep(0.947, 0.962, radius) * (1.0 - smoothstep(0.975, 0.999, radius));
	float ring = 1.0 - smoothstep(0.0, 0.13, abs(radius - 0.22 - fract(age) * 0.77));
	float warning = smoothstep(0.19, 0.21, radius) * (1.0 - smoothstep(0.21, 0.27, radius));
	ALBEDO = mix(vec3(1.38, 0.66, 0.075), vec3(1.56, 0.065, 0.08), step(1.0, age));
	ALPHA = clamp(warning + (ring * 0.43 * (1.0 - fract(age)) + band * (0.24 + 0.65 * tick)) * min(1.0, age), 0.0, 1.0);
}
