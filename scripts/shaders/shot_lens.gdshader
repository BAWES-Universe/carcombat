shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

// One quad per streak. Its long axis tracks the shot; the short axis tracks
// this camera, so both couch views see a continuously lit, soft-edged tail.
uniform vec4 ink : source_color;
uniform int kind; // 0 tracer, 1 flash
varying float along;
varying float seed;

void vertex() {
	mat4 mv = MODELVIEW_MATRIX;
	vec3 size = vec3(length(mv[0].xyz), length(mv[1].xyz), length(mv[2].xyz));
	vec3 dir = mv[2].xyz / max(0.00001, size.z);
	seed = fract(dot(MODEL_MATRIX[3].xyz, vec3(0.819, 0.153, 0.331)));
	along = 1.0;
	if (kind == 1) {
		mv[0] = vec4(size.x, 0.0, 0.0, 0.0);
		mv[1] = vec4(0.0, size.y, 0.0, 0.0);
	} else {
		// When looking down the barrel, hand off to a round glowing point.
		vec3 sight = normalize(mv[3].xyz);
		vec3 right = cross(dir, sight);
		float side = length(right);
		right = side < 0.001 ? vec3(1.0,0.0,0.0) : right / side;
		along = smoothstep(0.02, 0.25, side);
		// Both axes must point the same way in projection or the
		// streak shrinks to zero part way through this blend.
		vec3 face = cross(sight, right);
		float pixel = -2.0 * mv[3].z / (PROJECTION_MATRIX[1][1] * VIEWPORT_SIZE.y);
		size.x = max(size.x, min(1.3, 8.0 * pixel));
		mv[0] = vec4(right * size.x, 0.0);
		mv[1] = vec4(mix(face * size.x, dir * size.z, along), 0.0);
	}
	MODELVIEW_MATRIX = mv;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float flame;
	float glow;
	if (kind == 1) {
		// A six-point flare with a short, asymmetric camera streak.
		float a = atan(p.y,p.x) + seed * 6.28;
		float cut = abs(sin(3.0 * a));
		float star = exp2(-r * (4.0 + 28.0 * cut));
		float streak = exp2(-abs(p.y) * 73.0 - abs(p.x) * 2.5);
		glow = exp2(-r * 5.0) + star + streak * 0.68;
		flame = exp2(-r * 12.0) + star * 0.52;
	} else {
		float u = UV.y;
		float axial = smoothstep(0.0, 0.74, u) * (1.0 - smoothstep(0.87, 1.0, u));
		float d = mix(r, abs(p.x) / (0.25 + u * 0.75), along);
		float fade = mix(1.0, axial, along);
		flame = (1.0 - smoothstep(0.0, 0.27, d)) * fade;
		glow = exp2(-d * 4.0) * fade;
	}
	ALBEDO = ink.rgb * (1.7 * glow + 0.9 * flame) + vec3(1.8 * flame);
	ALPHA = 1.0 - smoothstep(0.77, 1.0, kind == 1 ? r : abs(p.x));
}
