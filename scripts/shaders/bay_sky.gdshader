shader_type sky;

// Hot band of smog over a violet sky, and a setting sun behind the cranes.
void sky() {
	vec3 d = EYEDIR;
	float h = max(d.y, 0.0);
	vec3 c = mix(vec3(0.58,0.085,0.19), vec3(0.068,0.04,0.19), smoothstep(0.0,0.31,h));
	c = mix(c, vec3(0.004,0.014,0.061), smoothstep(0.24,0.66,h));
	float r = distance(d, normalize(vec3(-0.43,0.23,-1.0)));
	c += vec3(1.4,0.32,0.045) * exp(-5.2*r);
	float slits = smoothstep(0.17,0.19,fract(h*51.0)) + step(0.213,h);
	c += vec3(3.5,1.9,0.44) * (1.0 - smoothstep(0.106,0.108,r)) * min(1.0,slits);
	COLOR = mix(vec3(0.012,0.021,0.061), c, smoothstep(-0.08,0.05,d.y));
}
