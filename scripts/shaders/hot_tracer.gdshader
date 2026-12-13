shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

// The original fixed-size, tapered exposure. The long axis follows the
// round. The short axis faces each split-screen camera independently.
uniform vec4 ink : source_color;
varying float along;

void vertex() {
	mat4 mv = MODELVIEW_MATRIX;
	float width = length(mv[0].xyz);
	vec3 sight = mv[3].xyz / max(0.00001, length(mv[3].xyz));
	vec3 axis = mv[2].xyz;
	vec3 right = cross(normalize(axis), sight);
	float side = length(right);
	right = side < 0.001 ? vec3(1.0, 0.0, 0.0) : right / side;
	along = smoothstep(0.02, 0.25, side);
	// Keep #73's handedness. The two axes must agree in projection
	// when the streak turns into a small round point head-on.
	vec3 face = cross(sight, right);
	mv[0] = vec4(right * width, 0.0);
	mv[1] = vec4(mix(face * width, axis, along), 0.0);
	MODELVIEW_MATRIX = mv;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float u = UV.y;
	float axial = smoothstep(0.0, 0.74, u) * (1.0 - smoothstep(0.87, 1.0, u));
	float d = mix(length(p), abs(p.x) / (0.25 + u * 0.75), along);
	float fade = mix(1.0, axial, along);
	float core = (1.0 - smoothstep(0.0, 0.20, d)) * fade;
	float glow = exp2(-d * 4.0) * fade;
	ALBEDO = ink.rgb * (1.7 * glow + 0.9 * core) + vec3(1.8 * core);
	ALPHA = 1.0 - smoothstep(0.77, 1.0, abs(p.x));
}
