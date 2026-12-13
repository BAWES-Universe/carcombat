shader_type spatial;
render_mode blend_mix, unshaded, skip_vertex_transform, depth_draw_never, shadows_disabled, cull_disabled;

// Cards in draw order: distant soot and rolling fire, the incandescent
// leading ball, then molten droplets. All follow actual physics samples.
uniform vec3 path[25];
uniform sampler2D field : filter_linear_mipmap, repeat_enable;
uniform int style;
uniform float ticks;
uniform float cooling;
uniform bool spent;
varying float strength;
varying float age;
varying float seed;
varying vec2 roll;

vec3 sample_at(float t) {
	float k = clamp(t, 0.0, 24.0);
	int i = min(23, int(k));
	return mix(path[i], path[i+1], fract(k) + step(24.0,k));
}

void vertex() {
	float id = UV2.x;
	bool drop = id > 12.5;
	bool ball = id > 11.5 && !drop;
	float t = 1.0 - id / 12.0;
	// Detached droplets stay with the sample they left as the shot moves.
	if (drop) { t = fract(ticks/24.0 + (id-13.0)/24.0); }
	float k = t*24.0;
	float cycle = drop ? floor(ticks-k+0.5) : id;
	seed = fract(sin(cycle*92.31 + float(style)) * 327.71);
	vec3 center = sample_at(k);
	vec3 tangent = sample_at(max(0.0,k-1.0)) - sample_at(k+1.0);
	vec3 axis = tangent / max(0.0001,length(tangent));
	vec2 p = UV*2.0-1.0;
	age = t + cooling;
	float life = max(0.0, 1.0-age);
	strength = smoothstep(k-0.8, k+0.2, ticks);
	float phi = seed * 6.28318;
	if (drop) {
		// An initial sideways spray, then a heavy, accelerating fall.
		center += vec3(cos(phi),0.0,sin(phi))*(0.56 + t*2.5);
		center.y += (seed-0.35)*1.9*t - 3.5*t*t;
	} else if (!ball) {
		center.y += t*(0.72 + seed*0.6);
		center.xz += vec2(cos(phi),sin(phi))*t*0.78;
	}
	vec3 eye = (VIEW_MATRIX*vec4(center,1.0)).xyz;
	vec3 dir = mat3(VIEW_MATRIX)*axis;
	float across = length(dir.xy);
	roll = across > 0.001 ? dir.xy/across : vec2(0.0,1.0);
	float pixel = 2.0*max(-eye.z,0.0)/(PROJECTION_MATRIX[1][1]*VIEWPORT_SIZE.y);
	// Fade the spent trail near the driver. A sideways view gets the
	// full length, a chase view keeps a gap above the car's roof.
	strength *= smoothstep(3.0,8.0,-eye.z);
	float size = min(clamp(pixel*26.0,1.96,3.15),max(0.01,-eye.z*0.13));
	if (drop) {
		vec2 down = (VIEW_MATRIX * vec4(0.0,-1.0,0.0,0.0)).xy;
		down = down/max(0.1,length(down));
		float width = clamp(2.7*pixel,0.085,0.22)*(0.65+0.7*seed);
		eye.xy += vec2(-down.y,down.x)*p.x*width + down*p.y*width*(1.4+t*3.7);
		strength *= smoothstep(0.02,0.16,t) * smoothstep(0.0,0.42,life);
	} else {
		if (ball) {
			strength = spent ? 0.0 : smoothstep(2.0,6.0,-eye.z);
			size *= 1.0 + 0.048*sin(0.9*ticks);
		} else {
			size *= (0.74 + 0.44*seed)*(1.0-0.31*t);
			strength *= smoothstep(0.0,0.48,life) * mix(0.28,0.96,smoothstep(0.05,0.54,across));
			strength *= 1.0 - smoothstep(0.05,0.92,t) * (1.0-smoothstep(0.09,0.65,across));
		}
		eye.xy += p*size;
	}
	VERTEX = eye;
}

void fragment() {
	vec2 p = UV*2.0-1.0;
	float r = length(p);
	if (r > 1.0 || strength < 0.003) { discard; }
	vec3 color;
	float a;
	if (UV2.x > 12.5) {
		float hot = 1.0-length(vec2(p.x,p.y-0.25));
		r = length(vec2(p.x/(0.66+0.36*p.y),p.y));
		color = mix(vec3(0.76,0.085,0.003),vec3(1.75,1.03,0.23),smoothstep(0.06,0.78,hot));
		a = (1.0-smoothstep(0.28,1.0,r))*(0.7+0.3*p.y);
	} else {
		bool ball = UV2.x > 11.5;
		vec2 q = vec2(dot(p,vec2(roll.y,-roll.x)),dot(p,roll));
		float clock = ticks/60.0 + cooling*0.32;
		// Bulge the surface over the front hemisphere. Two octaves of
		// advected noise pull the hot windows apart along the slipstream.
		vec2 st = q*(0.15 + r*r*0.055) + vec2(seed,0.47*clock + seed);
		float eddy = texture(field, st).r - 0.5;
		float detail = texture(field, st.yx*2.8 + eddy*0.36 - vec2(0.0,clock*0.31)).r - 0.5;
		float churn = 1.06*eddy + 0.53*detail;
		float boundary = r - churn*0.73;
		float heat = (ball ? 1.04 : 0.80) - 0.73*r + churn*1.27 - age*0.83;
		heat += 0.09*q.y - 0.055*abs(q.x);
		vec3 ash = mix(vec3(0.085,0.045,0.06),vec3(0.37,0.21,0.16),clamp(churn+0.46,0.0,1.0));
		color = mix(ash,vec3(0.76,0.055,0.008),smoothstep(-0.11,0.20,heat));
		color = mix(color,vec3(1.22,0.37,0.008),smoothstep(0.17,0.52,heat));
		color = mix(color,vec3(1.47,0.86,0.14),smoothstep(0.52,0.87,heat));
		color = mix(color,vec3(1.58,1.24,0.72),smoothstep(0.88,1.19,heat));
		a = (1.0-smoothstep(0.76,1.0,r))*(1.0-smoothstep(0.50,0.88,boundary));
		if (ball) {
			a = max(a,1.0-smoothstep(0.48,0.65,r));
			color += vec3(0.36,0.065,0.0)*(1.0-smoothstep(0.40,1.0,r));
		}
	}
	ALBEDO = OUTPUT_IS_SRGB ? color : color*color;
	ALPHA = a*strength;
}
