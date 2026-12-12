shader_type spatial;
// Diamond borders evoking al-Sadu strip weaving, in the colour of each stall.
void fragment() {
	vec2 p = UV * vec2(1., 2.5);
	float warp = sin(p.x * 210.0) * cos(p.y * 300.0);
	float hem = abs(fract(p.x*3.0)-0.5);
	float motif = abs(fract(p.y*3.0)-0.5) + hem;
	vec3 base = OUTPUT_IS_SRGB ? COLOR.rgb : pow(COLOR.rgb, vec3(2.2));
	vec3 wool = mix(base, vec3(0.035, 0.022, 0.033),step(0.31,hem));
	wool = mix(wool, vec3(0.96,0.77,0.5),max(step(0.44,hem),1.0-smoothstep(0.07,0.1,abs(motif-0.34))));
	ALBEDO = wool * (0.91 + warp * 0.085);
	ROUGHNESS = 0.96;
}
