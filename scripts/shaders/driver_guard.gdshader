shader_type spatial;
render_mode unshaded, blend_add, cull_back, depth_draw_never;

uniform vec3 tint : source_color;
uniform float strength = 1.0;

void fragment() {
	// Nearest cell of two interleaved triangular grids. A scan sweeps the armor upward.
	vec2 stride = vec2(1.0, 1.7320508);
	vec2 p = UV * vec2(26.0, 13.8564064);
	vec2 a = mod(p, stride) - stride * 0.5;
	vec2 b = mod(p + stride * 0.5, stride) - stride * 0.5;
	vec2 cell = abs(dot(a, a) < dot(b, b) ? a : b);
	float edge = max(cell.x, dot(cell, vec2(0.5, 0.8660254)));
	float line = smoothstep(0.44, 0.49, edge);
	float rim = pow(1.0 - clamp(dot(VIEW, NORMAL), 0.0, 1.0), 2.5);
	float sweep = 1.0 - smoothstep(0.0, 0.18, abs(fract(UV.y + TIME * 1.6) - 0.5));
	ALBEDO = tint;
	ALPHA = strength * (0.03 + 0.72 * rim + line * (0.11 + 0.4 * sweep));
}
