shader_type sky;

// Hot band of smog over a violet sky, and a setting sun behind the cranes.
float hash(vec2 p) {
	vec3 a = fract(p.xyx * vec3(0.1031, 0.1030, 0.0973));
	a += dot(a, a.yzx + 33.33);
	return fract((a.x + a.y) * a.z);
}

float mist(vec2 p) {
	vec2 i = floor(p);
	vec2 f = smoothstep(vec2(0.0), vec2(1.0), fract(p));
	return mix(mix(hash(i), hash(i+vec2(1,0)), f.x),
		mix(hash(i+vec2(0,1)), hash(i+vec2(1,1)),f.x), f.y);
}

void sky() {
	vec3 d = EYEDIR;
	float h = max(d.y, 0.0);
	vec3 c = mix(vec3(0.58,0.085,0.19), vec3(0.068,0.04,0.19), smoothstep(0.0,0.31,h));
	c = mix(c, vec3(0.004,0.014,0.061), smoothstep(0.24,0.66,h));
	float r = distance(d, normalize(vec3(-0.43,0.23,-1.0)));
	c += vec3(1.4,0.32,0.045) * exp(-5.2*r);
	// Layered clouds and a rim of incandescent haze behind the port.
	vec2 uv = d.xz * vec2(1.4,2.8) / (0.06 + h);
	float m = mist(uv)*0.54 + mist(uv*2.15)*0.26 + mist(uv*5.7)*0.14 + mist(uv*14.0)*0.06;
	float cloud = smoothstep(0.40, 0.69, m) * smoothstep(0.03,0.23,h);
	c = mix(c, vec3(0.08,0.045,0.12) + vec3(1.6,0.44,0.23)*exp(-3.9*r), cloud * 0.86);
	c += vec3(0.45,0.13,0.11)*smoothstep(0.36,0.50,m)*(1.0-cloud)*exp(-1.9*r);
	float slits = smoothstep(0.17,0.19,fract(h*51.0)) + step(0.213,h);
	c += vec3(3.5,1.9,0.44) * (1.0 - smoothstep(0.106,0.108,r)) * min(1.0,slits);
	COLOR = mix(vec3(0.012,0.021,0.061), c, smoothstep(-0.08,0.05,d.y));
}
