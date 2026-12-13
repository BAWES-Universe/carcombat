shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, skip_vertex_transform;

// The same local +Z mesh fans forward at the muzzle and bounces off
// surface normals on contact. Quads expand in each viewer's own plane.
uniform int kind; // muzzle, bodywork, scenery
uniform float age;
uniform float seed;
uniform bool muted;
uniform sampler2D field : filter_linear_mipmap, repeat_enable;
varying float gain;
varying float variation;

void vertex() {
	bool muzzle = kind == 0;
	float id = mod(UV2.x+1.0,muzzle ? 7.0 : 15.0);
	vec2 p = UV*2.0-1.0;
	vec3 eye = MODELVIEW_MATRIX[3].xyz;
	float px = 2.0*max(0.0,-eye.z)/(PROJECTION_MATRIX[1][1]*VIEWPORT_SIZE.y);
	float a = id*2.39996 + seed*6.283;
	float h = fract(id*0.618 + seed);
	variation = h;
	float t = age*(1.0+h*0.52);
	gain = (1.0 - smoothstep(0.25,1.0,t))*smoothstep(1.0,4.0,-eye.z);
	if (id < 0.5) {
		float flare = muzzle ? 1.0-age*0.58 : 1.0-smoothstep(0.0,0.38,age);
		float size = muzzle ? 0.86 : 0.93;
		size = clamp(23.0*px,size,2.45)*flare;
		if (muted) { size *= 0.58; }
		eye.xy += p*size*vec2(1.47,1.0);
		gain = (1.0-smoothstep(0.60,1.0,age))*smoothstep(1.0,4.0,-eye.z);
	} else {
		float forward = muzzle ? (id < 1.5 ? 1.0 : 0.49+0.47*h) : (0.08+0.76*h*h);
		vec3 axis = vec3(vec2(cos(a),sin(a))*sqrt(max(0.0,1.0-forward*forward)),forward);
		vec3 travel = mat3(MODELVIEW_MATRIX)*axis;
		float radius = muzzle ? 0.88 : 2.4 + h*2.6;
		float along = muzzle ? age*0.63 : (1.0 - (1.0-age)*(1.0-age));
		eye += radius*along*travel;
		vec3 down = VIEW_MATRIX[1].xyz;
		if (!muzzle) {
			eye -= down*age*age*1.36;
			travel -= down*age*0.68;
		}
		vec3 ray = eye / max(0.0001,length(eye));
		vec3 right = cross(ray,travel);
		float across = length(right);
		right = across > 0.001 ? right / across : vec3(1.0,0.0,0.0);
		float width = muzzle ? 0.115 : 0.058;
		width = clamp(px*(muzzle ? 3.5 : 2.4),width,0.48);
		eye += right*p.x*width;
		float streak = muzzle ? (id < 1.5 ? 2.05 : 0.53+h*0.46) : (0.68+h*0.91);
		eye += travel*UV.y*streak*(1.0-0.72*age);
		eye += cross(right,ray)*p.y*width;
	}
	VERTEX = eye;
}

void fragment() {
	vec2 p = UV*2.0-1.0;
	float d;
	float alpha;
	bool flash = UV2.x > (kind == 0 ? 5.5 : 13.5);
	if (flash) {
		float r = length(p*vec2(1.41,1.0));
		float angle = atan(p.y,p.x+0.0001)+seed*6.283;
		float rays = pow(abs(cos(3.0*angle)),12.0);
		float noise = texture(field,UV*0.35+vec2(seed,age*0.48)).r-0.5;
		d = r*(1.0-0.38*rays+0.95*noise);
		float streak = exp2(-abs(p.y)*32.0)*(1.0-smoothstep(0.14,1.0,abs(p.x)));
		alpha = max(streak,1.0-smoothstep(0.17,0.80,d))*(1.0-smoothstep(0.73,1.0,length(p)));
		d = min(d,1.0-streak)*1.14;
	} else {
		d = abs(p.x) / (1.02-0.7*UV.y);
		alpha = (1.0-smoothstep(0.44,1.0,d))*(1.0-smoothstep(0.49,1.0,UV.y));
	}
	float heat = clamp(1.0-d*1.2-age*0.71+variation*0.16+(flash ? 0.29 : 0.0),0.0,1.0);
	vec3 base = kind == 1 ? vec3(1.25,0.63,0.075) : vec3(1.17,0.36,0.015);
	vec3 c = mix(vec3(0.42,0.046,0.011),base,smoothstep(0.06,0.48,heat));
	c = mix(c,vec3(1.68,1.52,1.08),smoothstep(0.58,0.98,heat));
	ALBEDO = OUTPUT_IS_SRGB ? c : c*c;
	ALPHA = gain*alpha*(muted && flash ? 0.32 : 1.0);
}
