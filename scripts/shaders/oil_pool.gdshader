shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never;

// Bubbling fuel, flame fronts and a charred rim at the actual hazard radius.
uniform sampler2D noise_field : repeat_enable, filter_linear_mipmap;
uniform float burn = 1.0;

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float t = TIME * 0.13;
	float a = texture(noise_field, UV * 1.75 + vec2(t, -t)).r;
	float b = texture(noise_field, UV.yx * 5.8 + vec2(a * 0.18, t * 1.7)).r;
	float fuel = a * 0.68 + b * 0.32;
	float contour = r + (fuel - 0.5) * 0.12;
	float lip = smoothstep(0.82, 0.94, contour) * (1.0 - smoothstep(0.94, 0.98, contour));
	float temperature = (fuel - 0.2) * 1.39 + lip * 0.45 - (1.0 - burn) * 0.54;
	vec3 oil = vec3(0.025, 0.018, 0.023);
	vec3 coal = mix(oil, vec3(0.79, 0.065, 0.009), smoothstep(0.27, 0.62, temperature));
	ALBEDO = mix(coal, vec3(1.95, 0.82, 0.09), smoothstep(0.54, 0.86, temperature));
	ALPHA = burn * (1.0 - smoothstep(0.93, 1.0, contour)) * (0.75 + lip * 0.25);
}
