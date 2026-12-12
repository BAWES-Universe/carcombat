shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never;

// An Al Sadu-inspired diamond band on the leading edge of a driver's pulse.
uniform vec3 tint : source_color;
uniform float phase = 0.0;
uniform float count = 48.0;

void fragment() {
	vec2 p = vec2(fract(UV.x * count + phase * 1.4) * 2.0 - 1.0, (UV.y - 0.25) * 4.0);
	float line = abs(p.x) + abs(p.y);
	float weave = 1.0 - smoothstep(0.064, 0.17, abs(line - 0.72));
	float core = 1.0 - smoothstep(0.12, 0.36, line);
	float edge = 1.0 - smoothstep(0.77, 0.96, abs(p.y));
	float bands = 1.0 - smoothstep(0.045, 0.16, abs(abs(p.y) - 0.85));
	float glow = 0.23 * edge + 0.45 * core + 0.66 * weave + bands;
	ALBEDO = tint * tint + vec3(0.15) * bands;
	ALPHA = min(0.84, glow) * (1.0 - smoothstep(0.48, 1.0, phase));
}
