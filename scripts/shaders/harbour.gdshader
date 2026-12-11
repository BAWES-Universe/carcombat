shader_type spatial;
render_mode unshaded;

// Chopped reflections of the distant city. No second camera or reflection probe.
void fragment() {
	vec2 p = UV * 520.0 - 260.0;
	float swell = sin(p.y * 2.5 + TIME + sin(p.x * 0.43)) * 0.48;
	float ripple = sin(p.x * 0.87 + 3.8 * p.y + TIME * 1.41) * 0.23;
	float wave = swell + ripple;
	float strip = sin(p.x * 0.35 + 2.4 * wave) + 0.6 * sin(p.x * 0.81 + wave);
	vec3 glow = mix(vec3(0.01,0.23,0.52),vec3(0.87,0.12,0.04),smoothstep(-48.0,48.0,p.y));
	ALBEDO = vec3(0.025,0.032,0.095) + vec3(0.012,0.026,0.045)*wave;
	ALBEDO += glow * smoothstep(0.96,1.55,strip) * smoothstep(-0.25,0.75,wave);
}
