shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;

// Blackened fuel, molten seams and a continuous boundary at the danger radius.
uniform sampler2D noise_field : repeat_enable, filter_linear_mipmap;
uniform float burn = 1.0;

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float t = TIME * 0.13;
	float a = texture(noise_field, UV * 1.75 + vec2(t, -t)).r;
	float b = texture(noise_field, UV.yx * 5.8 + vec2(a * 0.18, t * 1.7)).r;
	float fuel = a * 0.68 + b * 0.32;
	float contour = r + (fuel - 0.5) * 0.19;
	float lip = smoothstep(0.65,0.86,contour) * (1.0 - smoothstep(0.86,1.0,contour));
	float wave = 0.5 + 0.5 * sin(contour * 45.0 - t * 28.0 + b * 3.0);
	float heat = (fuel - 0.24) * 1.35 + lip * 0.33 + wave * 0.12 - (1.0 - burn) * 0.58;
	vec3 coal = mix(vec3(0.054,0.026,0.025),vec3(0.58,0.055,0.008),smoothstep(0.22,0.56,heat));
	vec3 fire = mix(coal,vec3(1.37,0.33,0.02),smoothstep(0.51,0.81,heat));
	fire = mix(fire,vec3(1.9,1.19,0.19),smoothstep(0.78,1.09,heat));
	// Keep the perimeter readable when the flames cool.
	float aa = clamp(fwidth(r),0.002,0.04);
	float edge = smoothstep(0.927-aa,0.957,r);
	float line = 1.0 - smoothstep(0.006,0.006+aa,abs(r-0.973));
	fire = mix(fire,vec3(0.18,0.037,0.009),edge);
	vec3 boundary = mix(vec3(1.2,0.26,0.028),vec3(1.78,0.92,0.11),smoothstep(0.24,0.78,b));
	fire = mix(fire,boundary,line);
	if (!OUTPUT_IS_SRGB) { fire *= fire; }
	ALBEDO = fire;
	ALPHA = burn * (1.0 - smoothstep(0.985-aa,1.0,r)) * (0.84 + edge * 0.16);
}
