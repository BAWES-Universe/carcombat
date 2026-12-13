shader_type spatial;
render_mode cull_disabled, specular_schlick_ggx;

uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
uniform vec3 accent : source_color = vec3(1.0);
uniform vec3 enamel : source_color = vec3(0.65,0.13,0.075);
varying vec3 point;
varying vec3 plane;

void vertex(){
	point = VERTEX;
	plane = abs(NORMAL);
	float phase = MODEL_MATRIX[3].x * 0.175;
	float t = TIME * 1.6 + phase;
	if (UV.y > 0.5 && UV.y < 2.5) {
		// Walking beam around the saddle bearing, the polish rod follows vertically.
		float r = sin(t) * 0.155;
		vec2 arm = point.yz - vec2(9.5, 0.);
		mat2 turn = mat2(vec2(cos(r), sin(r)), vec2(-sin(r), cos(r)));
		if (UV.y < 1.5) {
			VERTEX.yz = turn * arm + vec2(9.5, 0.);
			NORMAL.yz = turn * NORMAL.yz;
		} else {
			VERTEX.y -= sin(r) * arm.y;
		}
	}
	if (UV.y > 2.5) {
		float wave = sin(t * 2.5 + point.z * 2.2 + point.y + point.x * 1.5);
		if (UV.y < 3.5) VERTEX.z += wave * 0.14;
		else VERTEX.x += wave * 0.085;
	}
}

// Horizontal rows of Sadu-inspired lozenges and edge braiding.
vec3 weave(vec2 p) {
	vec2 tile = abs(fract(p * vec2(2.0, 1.0)) - 0.5);
	float d = tile.x + tile.y * 2.1;
	vec3 ruby = vec3(0.74, 0.095, 0.06);
	vec3 ink = vec3(0.094, 0.062, 0.056);
	vec3 cream = vec3(1.0, 0.93, 0.75);
	vec3 dye = d < 0.28 ? ink : d < 0.48 ? cream : ruby;
	if (tile.y > 0.295) dye = ink;
	if (tile.y > 0.34 && tile.y < 0.39) dye = cream;
	if (tile.y > 0.43) dye = tile.x < 0.25 ? vec3(1.0, 0.56, 0.06) : ruby;
	return mix(dye, vec3(0.68,0.19,0.12), smoothstep(0.04, 0.4, fwidth(p.x)+fwidth(p.y)));
}

void fragment() {
	NORMAL = faceforward(NORMAL, -VIEW, NORMAL);
	int finish = int(UV.x+0.5);
	vec2 p = plane.y > 0.55 ? point.xz : plane.z > plane.x ? point.xy : point.zy;
	vec3 tint = COLOR.rgb;
	if (finish == 3) {
		float band = fract((plane.y > 0.55 ? point.x : point.y) * 0.79);
		bool stripe = band < 0.115 || (band > 0.16 && band < 0.19);
		tint = stripe ? vec3(0.74,0.68,0.55) : tint;
	}
	if (finish == 4) tint = weave(p);
	if (finish == 7) tint = fract(p.y * 0.57) < 0.52 ? tint : vec3(1., 0.94, 0.80);
	if (finish == 8) tint = fract((p.x + p.y)*0.9) < 0.47 ? tint : vec3(0.12, 0.105, 0.08);
	vec2 tex = finish == 2 ? p*vec2(0.15,2.15) : p*0.285;
	float dust = texture(grain, tex).r;
	float spots = texture(grain, tex*vec2(2.8, 0.92)).r;
	float patina = clamp(1.0 + (dust - 0.5)*0.9 + (spots-0.5)*0.6, 0.55, 1.22);
	float ao = smoothstep(-0.3, 2.2, point.y);
	ROUGHNESS = 0.95;
	// Rolled galvanized sheet and the raised seams on the grain bins.
	if (finish == 11) {
		float detail = 1.0 - smoothstep(0.04,0.13,fwidth(point.y));
		float ripple = sin(point.y*37.0);
		tint *= 1.0 - detail * (0.085 + ripple*0.09);
	}
	if (finish == 1 || finish == 11) {
		ROUGHNESS = clamp(dust, 0.48, 0.88);
		METALLIC = 0.27;
		tint = mix(vec3(0.47,0.23,0.095), tint, smoothstep(0.22, 0.5, dust+spots*0.28));
	}
	// Keep the fine weave out of the horizon and split-screen shimmer.
	if (finish == 3 || finish == 4 || finish == 6) {
		float detail = 1.0 - smoothstep(0.013,0.045,fwidth(p.y));
		tint *= 1.0 - detail * (0.067 + 0.065 * sin(p.y*169.0));
	}
	if (!OUTPUT_IS_SRGB) tint = pow(tint, vec3(2.2));
	if (finish == 10) tint = enamel;
	ALBEDO = tint * patina * mix(0.58,1.0,ao);
	if (finish == 6 || finish == 7) ALBEDO *= accent;
	if (finish == 5) EMISSION = tint * (3.0 + 0.24 * sin(TIME*9.0 + point.z*5.0));
}
