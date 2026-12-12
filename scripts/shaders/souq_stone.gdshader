shader_type spatial;

// Matte limestone and timber at human scale. The upper routes are marked by
// rows of stepped diamonds echoing the woven Sadu hangings in the shops.
uniform sampler2D chips : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D grain : repeat_enable, hint_normal;
uniform bool floor_tile;
varying vec3 world;
varying vec2 plane;
varying float roof;

void vertex() {
	world = (MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
	vec3 n = abs(normalize(mat3(MODEL_MATRIX)*NORMAL));
	plane = n.y > 0.6 ? world.xz : vec2(n.x>n.z ? world.z : world.x,world.y);
	roof = n.y;
}

float edge(float distance_from, float width, float aa){
	return 1.0 - smoothstep(width, width+aa, abs(distance_from));
}

void fragment() {
	vec2 p = plane;
	float aa = clamp(length(fwidth(p))*0.4,0.003,1.0);
	float salt = texture(chips,p/6.5).r;
	float age = texture(chips,p/24.0).r;
	vec3 base = COLOR.rgb;
	vec3 glow = vec3(0.0);
	float damp = 0.0;
	float scatter = 0.0;
	if(floor_tile && roof>0.6){
		vec2 v = abs(p);
		float d = length(v);
		vec2 uv = vec2(p.x+0.4*mod(floor(p.y/0.56),2.0),p.y);
		vec2 pitch = vec2(0.8,0.56);
		vec2 m = abs(fract(uv/pitch)-0.5)*pitch;
		float seam = edge(min(m.x,m.y),0.01,aa)*(1.0-smoothstep(0.03,0.1,aa));
		float chip = fract(52.982*fract(dot(floor(uv/pitch),vec2(0.0671,0.00583))));
		float boundary = max(edge(v.x-13.,0.5,aa),edge(v.y-42.,0.3,aa));
		float ribbon = max(edge(v.x-14.3,0.06,aa),edge(v.y-43.,0.06,aa));
		float oct = max(max(v.x,v.y),dot(v,vec2(0.7071)));
		boundary = max(boundary, edge(oct-9.7,0.8,aa));
		base = mix(vec3(0.42,0.33,0.32), vec3(0.20,0.29,0.37),smoothstep(0.34,0.69,age));
		base = mix(base,vec3(0.25,0.15,0.12),smoothstep(67.0,92.0,d));
		base = mix(base,vec3(0.056,0.19,0.22),boundary);
		base = mix(base,vec3(0.73,0.51,0.28),max(ribbon,edge(oct-9.7,0.085,aa)));
		damp = smoothstep(0.19,0.65,age+0.2*salt);
		if(world.y>0.06){
			// Edge bands and arrows are painted directly on the walkable surfaces.
			vec2 weave = v;
			if (v.x<22.0 && v.y<36.0){
				weave = vec2(v.y<10.0?v.y+29.0:v.y+2.0,v.x);
			}
			float side = abs(weave.x-29.0);
			base = vec3(0.72,0.48,0.35);
			float accent = edge(side,5.4,aa);
			base = mix(base,vec3(0.48,0.071,0.06),accent);
			float diamonds = abs(fract(weave.y/3.5)-0.5)*2.0+abs(side-3.8)*0.91;
			float warp = max(edge(side-2.7,0.1,aa),edge(side-5.1,0.17,aa));
			warp=max(warp,edge(diamonds-0.72,0.12,aa));
			float arrow = edge(mod(weave.y-side*0.72,5.)-1.,0.41,aa)*edge(side,2.38,aa);
			float paint = max(warp, arrow*step(37.0,v.y));
			base = mix(base,vec3(0.97,0.73,0.39),paint);
			glow = vec3(0.93,0.35,0.09)*paint*0.48;
			damp *= 0.4;
		}
		base *= (0.90+0.21*chip)*(1.0-0.66*seam);
		vec2 bump = texture(grain,p/6.5).xy-0.5;
		NORMAL = normalize(NORMAL+mat3(VIEW_MATRIX)*vec3(bump.x,0.0,-bump.y)*0.38);
		// Repeated pools of amber light from the arcade, even on low-end GPUs.
		vec2 lamp = vec2(min(abs(v.x-14.),abs(v.x-44.)),min(abs(v.y-12.),abs(v.y-32.)));
		scatter = (1.0-smoothstep(0.5,7.0,length(lamp)))*(1.0-step(1.0,world.y));
	} else if(floor_tile){
		// Inlaid brass and turquoise on the vertical faces of the ramps.
		float band = edge(world.y-1.15,0.39,aa);
		float diamond = abs(fract(p.x/1.8)-0.5)+abs(world.y-1.15);
		float brass = max(edge(diamond-0.31,0.04,aa),edge(world.y-1.74,0.06,aa));
		base = mix(vec3(0.77,0.45,0.29),vec3(0.05,0.27,0.29),band);
		glow = vec3(0.96,0.49,0.09)*brass*0.41;
		scatter = 0.26;
	} else {
		base *= mix(0.52,1.0,smoothstep(0.0,1.65,world.y));
		scatter = 0.49*(1.-smoothstep(2.0,7.0,world.y));
	}
	if (!OUTPUT_IS_SRGB) { base = pow(max(base,vec3(0.0)),vec3(2.18)); }
	ALBEDO = base*(0.29+0.86*salt+0.47*age);
	ROUGHNESS = 0.77+0.14*salt-0.59*damp;
	METALLIC = 0.07+0.10*damp;
	EMISSION = glow + base*vec3(0.91,0.51,0.24)*(scatter+0.04);
}
