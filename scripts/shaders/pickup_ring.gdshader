shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never, shadows_disabled;

// A rotating band of interlocking diamonds, drawn from Al Sadu weaves.
// The outer broken rim and white studs keep the pad legible against sunlit sand.
uniform vec3 tint : source_color;
uniform bool ready = true;

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float a = atan(p.y, p.x + 0.00001) / TAU;
	float aa = clamp(fwidth(r), 0.004, 0.065);
	float rim = 1.0 - smoothstep(0.025, 0.025 + aa, abs(r - 0.935));
	float glow = 1.0 - smoothstep(0.0, 0.26, abs(r - 0.91));
	float gap = smoothstep(0.045, 0.06, abs(fract(8.0*a) - 0.5));
	float rail = rim * gap;
	float studs = 0.0;
	if (ready) {
		float x = abs(fract((a + TIME * 0.05)*16.0) - 0.5);
		float d = x*0.28 + abs(r-0.717);
		rail += 1.0 - smoothstep(0.012, 0.012+aa, abs(d-0.115));
		studs = 1.0 - smoothstep(0.025, 0.025+aa, d);
		float chase = 1.0 - smoothstep(0.0, 0.15, abs(fract(a*2.0 - TIME * 0.7) - 0.5));
		studs += rim * chase;
	}
	ALBEDO = tint * (rail*1.9 + glow*0.32) + vec3(1.3)*studs;
	ALPHA = ready ? 0.96 : 0.14;
}
