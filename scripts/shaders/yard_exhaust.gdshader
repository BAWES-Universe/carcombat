shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, skip_vertex_transform;

uniform sampler2D noise_field : repeat_enable, filter_linear_mipmap;
uniform vec3 tint : source_color = vec3(0.24, 0.205, 0.193);
varying float density;
varying vec2 phase;

void vertex() {
	// Stack exhaust rises vertically before catching the prevailing easterly wind.
	float t = fract(TIME * 0.058 + INSTANCE_CUSTOM.x);
	vec3 center = MODEL_MATRIX[3].xyz;
	center.y += t * 24.0;
	center.xz += vec2(39.0, -8.2) * t * t;
	center.z += sin(t * 8.0 + INSTANCE_CUSTOM.y) * t * 4.0;
	float radius = mix(4.4, 24.0, t);
	vec3 eye = (VIEW_MATRIX * vec4(center, 1.0)).xyz;
	eye.xy += VERTEX.xy * radius;
	VERTEX = eye;
	density = smoothstep(0.0, 0.075, t) * (1.0 - smoothstep(0.22, 1.0, t));
	phase = vec2(INSTANCE_CUSTOM.y, t * 0.28);
}

void fragment() {
	float n = texture(noise_field, UV * 0.6 + phase).r;
	float r = length(UV * 2.0 - 1.0);
	ALBEDO = tint;
	ALPHA = (1.0 - smoothstep(0.05, 1.0, r)) * density * clamp((n - 0.2) * 0.87, 0.0, 0.36);
}
