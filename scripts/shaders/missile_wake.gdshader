shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

uniform vec3 path[19]; // missile_wake.gd samples, newest first
uniform sampler2D field : filter_linear_mipmap, repeat_enable;
uniform vec4 ink : source_color;
uniform float span;
uniform float cooling;

void vertex() {
	int i = int(VERTEX.x);
	vec3 center = path[i];
	vec3 axis = path[max(i - 1,0)] - path[min(i + 1,18)];
	vec3 right = cross(axis, CAMERA_POSITION_WORLD - center);
	right /= max(0.0001, length(right));
	float age = UV.x + cooling;
	vec3 offset = right * (UV.y - 0.5) * span * (0.67 + age * 1.65);
	VERTEX = (center - MODEL_MATRIX[3].xyz) + offset;
}

void fragment() {
	float age = UV.x + cooling;
	float noise = texture(field, vec2(UV.x * 3.75 + TIME * 0.37, UV.y * 0.27)).r;
	float x = abs(UV.y * 2.0 - 1.0);
	float density = 1.0 - smoothstep(0.10, 0.97, x - age * (noise - 0.5));
	float heat = exp2(-age * 11.0);
	vec3 smoke = mix(vec3(0.16,0.15,0.18),vec3(0.85,0.82,0.74),noise);
	vec3 color = mix(smoke, ink.rgb * 2.3, heat);
	ALBEDO = color + vec3(heat * density);
	ALPHA = density * (0.7 + heat) * (1.0 - smoothstep(0.09,1.0,age)) * (1.0 - smoothstep(0.77,1.0,x));
}
