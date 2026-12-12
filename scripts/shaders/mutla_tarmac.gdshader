shader_type spatial;

// The lane centre is defined in metres. A single material covers the smooth
// embankment, raised deck and both tunnels so the white lines meet the span.
uniform sampler2D concrete : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D sand : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D grain : hint_normal, repeat_enable, filter_linear_mipmap;
varying vec3 pos;

void vertex() {
	pos = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz;
}

float stroke(float dist, float size, float aa) {
	return 1.0-smoothstep(size,size+aa,abs(dist));
}

void fragment() {
	vec2 p = pos.xz;
	float aa = clamp(length(fwidth(p)) * 0.48, 0.01, 1.25);
	float noise = texture(sand,p*0.028).r;
	float sandtex = texture(sand,p*0.19).r;
	float tar = texture(concrete,p*0.23).r * 0.57 + texture(concrete,p*0.055).r * 0.43;
	float grit = smoothstep(0.2, 0.76, tar);
	vec3 dirt_col = mix(vec3(0.22,0.112,0.039),vec3(0.65,0.47,0.27),sandtex) * (0.65+noise*0.6);
	// Gradually buried frontage roads trace the rims and join the ramps.
	float launch = abs(abs(p.y)-64.0);
	float n = pos.y > 6.9 ? 200.0 : abs(p.x);
	float e = pos.y < 1.0 && abs(p.x) < 51.0 ? 200.0 : abs(p.y);
	float slip = abs(abs(p.x+4.0)-32.0);
	float lane = min(min(n,e),min(slip+3.3,launch+4.0));
	float verge = abs(length(p)-88.0);
	lane = min(lane,verge + 4.0);
	float dust = smoothstep(6.4,11.0,lane+2.6*(noise-0.52)+grit);

	float road = min(n,e);
	float travel = e < n ? p.x : p.y;

	float join = e < n ? 1.0 : smoothstep(4.0,9.0,launch);
	float white = stroke(road-4.2,0.08,aa)*step(0.49,fract(travel/6.5));
	white += stroke(road-8.5,0.115,aa);
	float stripe = stroke(road-0.24,0.065,aa) + stroke(road-9.1,0.18,aa);

	float split_lines = stroke(slip-5.15,0.10,aa) * step(0.44,fract(p.y/4.0));
	white = white * join + split_lines * smoothstep(14.0,20.0,abs(p.y))*(1.0-smoothstep(46.0,56.0,abs(p.y)));
	float diagonal = abs(fract((p.x + p.y) * 0.23) - 0.5);
	stripe = max(stripe*join,stroke(road-10.2,0.65,aa)*step(0.19,diagonal)*join);
	float arrow = mod(abs(p.y),7.0)-1.5;
	float roadmark = slip;
	stripe += stroke(arrow-roadmark*0.65,0.4,aa) * step(roadmark,2.1) *
		smoothstep(19.0,25.0,abs(p.y)) * (1.0-smoothstep(41.0,46.0,abs(p.y)));
	// Worn wheel paths and dashed resurfacing seams.
	float track = stroke(abs(road-2.1)-0.99,0.27,0.33+aa)+stroke(abs(road-6.3)-0.99,0.24,0.33+aa);
	float crack = stroke(fract(travel*0.141+noise*0.13)-0.45,0.003,aa*0.106);
	vec3 asphalt = mix(vec3(0.017,0.017,0.022),vec3(0.113,0.101,0.093),tar*1.28);
	asphalt *= 1.0 - track * 0.35 - crack*0.42;
	vec3 base = mix(asphalt,dirt_col,dust);
	base = mix(base,vec3(0.99,0.98,0.87),clamp(white * (0.44+grit),0.0,1.0));
	base = mix(base,vec3(1.0,0.59,0.05),clamp(stripe * (0.54+grit),0.0,1.0));
	if (OUTPUT_IS_SRGB) base = pow(max(vec3(0),base),vec3(0.76));
	ALBEDO = base;
	ROUGHNESS = 0.74 + dust*0.22 + 0.045 * track;
	vec2 bump = texture(grain,p*0.18).xy-0.5;
	NORMAL = normalize(NORMAL + mat3(VIEW_MATRIX) * vec3(bump.x,0.0,bump.y) * (0.29+dust*0.5));
}
