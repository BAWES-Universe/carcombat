shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform vec4 ink : source_color;
uniform sampler2D field : filter_linear_mipmap, repeat_enable;
uniform float age : hint_range(0, 1);

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float grit = texture(field, p * 0.82 + age * 0.12).r;
	float wave = r - 0.86 + (grit - 0.5) * 0.17;
	float edge = exp2(-abs(wave) * 54.0);
	float wake = exp2(-abs(wave + 0.08) * 7.0);
	float sparks = smoothstep(0.44, 0.8, grit);
	ALBEDO = ink.rgb * (edge + wake * sparks) + vec3(edge * 0.48);
	ALPHA = (1.0 - age) * (0.45 + sparks) * (1.0 - smoothstep(0.9, 1.0, r));
}
