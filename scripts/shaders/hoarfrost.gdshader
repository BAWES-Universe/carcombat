shader_type spatial;
render_mode unshaded, blend_mix, cull_back, depth_draw_never;

// Draw on the actual paint, armour and glass. Object-space ice travels with the car.
uniform sampler2D seams : repeat_enable, filter_linear_mipmap;
uniform sampler2D noise_field : repeat_enable, filter_linear_mipmap;
uniform float growth = 0.0;
uniform float thaw = 0.0;
varying vec3 point;
varying vec3 axis;

void vertex() {
	point = VERTEX;
	axis = abs(NORMAL);
	VERTEX += NORMAL * 0.003;
}

void fragment() {
	vec2 uv = axis.y > max(axis.x, axis.z) ? point.xz :
		(axis.x > axis.z ? point.zy : point.xy);
	float rough = texture(noise_field, uv * 0.52).r;
	float veins = texture(seams, uv * 0.286 + rough * 0.015).r;
	float edge = 1.0 - smoothstep(0.012, 0.077, veins);
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
	float snow = smoothstep(0.25, 0.96, rough + rim * 0.47 + axis.y * 0.15);
	float front = growth * 2.3 - 0.4 - point.y * 0.65 - rough;
	float freeze = smoothstep(-0.15, 0.16, front);
	float frost = 1.0 - smoothstep(0.0, 0.2, abs(front));
	vec3 base = mix(vec3(0.022, 0.23, 0.47), vec3(0.33, 0.71, 0.95), snow);
	ALBEDO = base + vec3(0.57, 0.93, 1.0) * (edge * (0.72 + 1.10 * thaw) + frost + rim * 0.45);
	ALPHA = freeze * clamp(0.49 + 0.33 * snow + edge + rim, 0.0, 0.91);
}
