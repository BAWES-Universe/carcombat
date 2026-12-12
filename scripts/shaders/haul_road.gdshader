shader_type spatial;

// Packed haul roads cut across the loose sand. The tyre pairs and paint are
// evaluated in metres, including on the oblique approach to the container gates.
uniform sampler2D sand : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_sand : hint_normal, repeat_enable, filter_linear_mipmap;
uniform sampler2D aggregate : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D stone : hint_normal, repeat_enable, filter_linear_mipmap;
varying vec2 site;

void vertex() {
	site = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

float tread(float d, float aa) {
	float t = abs(abs(d) - 1.05);
	return (1.0-smoothstep(0.14,0.22+aa,t)) * (0.72+0.28*step(0.058,t));
}

void fragment() {
	vec2 p = site;
	vec2 uv = p * 0.165;
	vec2 rock_uv = mat2(vec2(0.8,0.6),vec2(-0.6,0.8)) * p * 0.094;
	float aa = min(0.6, length(fwidth(p))*0.45);
	float r = length(p);
	float patch = texture(aggregate,p*0.016).r;
	float grit = texture(aggregate,rock_uv).r;
	float chips = texture(aggregate,rock_uv*2.4).r;
	float dune = texture(sand,uv).r;
	float wash = texture(sand,p*0.032).r;
	float lanes = min(abs(p.x),abs(p.y));
	float lane = min(lanes, min(abs(r - 33.0), abs(r - 74.0)));
	float packing = 1.0 - smoothstep(3.5,8.5,lane + 7.0*(patch-0.23) + 3.0*(wash-0.42));
	float tyre = tread(lanes - 1.6 + sin(r*0.16)*0.48,aa);
	tyre += tread(r - 32.0 - 0.5*sin(p.y*0.29),aa);
	tyre += tread(r - 74.0 + 0.4*sin(p.x*0.15),aa);
	tyre += tread(length(p - vec2(19.0,-21.0))-16.0,aa);
	float oil = smoothstep(0.30, 0.47, patch + grit*0.34 + chips*0.12) * packing;
	float wear = smoothstep(0.11,0.35,grit+chips*0.55);
	float stripe = 1.0 - smoothstep(0.11,0.14+aa,abs(lane-4.8));
	float skip = step(0.29,fract((p.x + p.y) / 6.0));
	float marker = stripe * skip * wear * (1.0-smoothstep(72.0,96.0,r));
	vec3 soil = vec3(0.92,0.56,0.31)*(dune*0.53 + wash*0.28);
	vec3 compact = vec3(0.48,0.36,0.285)*(grit*0.82 + chips*0.25 + 0.04);
	vec3 base = mix(soil, compact, packing*0.93);
	base *= 0.81 + 0.91*patch;
	base *= 1.0 - min(tyre,1.0) * wear * 0.65;
	base = mix(base,vec3(0.95,0.56,0.19), marker*0.78);
	ALBEDO = base * (1.0 - oil*0.55);
	ROUGHNESS = clamp(0.87 - packing*0.19 - oil*0.32 + 0.14*grit,0.18,0.98);
	NORMAL_MAP = mix(texture(normal_sand,uv).rgb,texture(stone,rock_uv).rgb,packing);
	NORMAL_MAP_DEPTH = 0.43 + 0.28*packing;
}
