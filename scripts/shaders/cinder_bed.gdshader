shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never;

uniform sampler2D field : repeat_enable, filter_linear_mipmap;

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float grit = texture(field, UV * 4.8).r;
	float spill = texture(field, (UV + 0.5) * 0.89).r;
	float r = length(p);
	float bed = r + (spill - 0.5) * 0.57 + (grit - 0.5) * 0.27;
	float ember = smoothstep(0.74, 0.86, grit) * (0.8 + 0.2 * sin(TIME * 3.0 + spill * 20.0));
	ALBEDO = vec3(0.037, 0.029, 0.031) + vec3(2.1, 0.34, 0.035) * ember;
	ALPHA = (1.0 - smoothstep(0.41, 0.96, bed)) * (1.0 - smoothstep(0.85, 1.0, r)) * 0.92;
}
