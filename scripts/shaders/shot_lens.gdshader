shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

// Six-point ignition flare for explosives. MG streaks have their own material.
uniform vec4 ink : source_color;
varying float seed;

void vertex() {
	mat4 mv = MODELVIEW_MATRIX;
	seed = fract(dot(MODEL_MATRIX[3].xyz, vec3(0.819, 0.153, 0.331)));
	mv[0] = vec4(length(mv[0].xyz), 0.0, 0.0, 0.0);
	mv[1] = vec4(0.0, length(mv[1].xyz), 0.0, 0.0);
	MODELVIEW_MATRIX = mv;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float a = atan(p.y,p.x) + seed * 6.28;
	float cut = abs(sin(3.0 * a));
	float star = exp2(-r * (4.0 + 28.0 * cut));
	float streak = exp2(-abs(p.y) * 73.0 - abs(p.x) * 2.5);
	float glow = exp2(-r * 5.0) + star + streak * 0.68;
	float flame = exp2(-r * 12.0) + star * 0.52;
	ALBEDO = ink.rgb * (1.7 * glow + 0.9 * flame) + vec3(1.8 * flame);
	ALPHA = 1.0 - smoothstep(0.77, 1.0, r);
}
