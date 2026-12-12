shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never;

uniform vec3 tint : source_color;
uniform float phase = 0.0;
uniform bool siphon;

void fragment() {
	float line = 1.0 - abs(UV.y * 2.0 - 1.0);
	float core = smoothstep(0.73, 1.0, line);
	float flow = 1.0 - smoothstep(0.0, 0.31, abs(UV.x - phase));
	float pulse = 0.5 + 0.5 * sin(66.0 * phase + UV.x * 9.0);
	ALBEDO = tint * (0.77 + 1.1 * flow) + vec3(0.7) * core;
	ALPHA = (siphon ? (0.26 + flow) : (0.48 + pulse * 0.58)) *
		(0.54 * line + core) * (1.0 - smoothstep(0.64, 1.0, phase));
}
