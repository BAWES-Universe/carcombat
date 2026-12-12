shader_type spatial;

// Dust-softened terraces of Jal az-Zor. Wind-scoured light gravel on top,
// warm exposed bands in the cuts. Mapped in metres along the ridgeline.
uniform sampler2D rock : repeat_enable, filter_linear_mipmap;
uniform sampler2D sand : repeat_enable, filter_linear_mipmap;
varying vec3 p;
varying float slope;

void vertex() {
	p = VERTEX;
	slope = NORMAL.y;
}

void fragment() {
	vec2 f = vec2(p.x + 0.43*p.z, p.y);
	float grain = texture(rock,f*0.07).r;
	float detail = texture(sand,p.xz*0.12).r;
	float variation = texture(rock,p.xz*0.023).r;
	float y = p.y + 3.3 * variation+0.75*grain + 1.4 * sin(p.x * 0.029 + p.z * 0.017);
	float mineral = sin(y*1.45 + 1.2 * sin(y * 0.83)) * 0.5 + 0.5;
	vec3 exposed = mix(vec3(0.20,0.095,0.053),vec3(0.35,0.18,0.085),mineral);
	vec3 limestone = mix(exposed,vec3(0.51,0.32,0.18),smoothstep(0.71,0.98,slope-0.37*variation));
	vec3 tint = limestone * (grain*0.83+0.56*detail+0.36) * (0.72+variation*0.44);
	ALBEDO=tint;
	ROUGHNESS=0.97;
}
