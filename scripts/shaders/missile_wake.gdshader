shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, skip_vertex_transform;

// The curve stays on the simulated path. Expand in each camera independently
// so a second seat and a spectator see the same turn from different sides.
uniform vec3 path[25];
uniform sampler2D field : filter_linear_mipmap, repeat_enable;
uniform int style;
uniform float body_scale = 1.0;
uniform float cooling;
uniform bool spent;
const int HOMING = 1;
const int POWER = 2;
const int ICE = 3;
const int EMBER = 4;
varying float visibility;
varying float alignment;

void vertex() {
	int i = int(UV.x * 24.0 + 0.5);
	bool head = UV2.x > 2.5;
	if (head) { i = 0; }
	vec3 eye = (VIEW_MATRIX * vec4(path[i],1.0)).xyz;
	vec3 axis = mat3(VIEW_MATRIX) * (path[max(i-1,0)] - path[min(i+1,24)]);
	float travel = length(axis);
	axis /= max(0.0001,travel);
	vec3 sight = -eye / max(0.0001,length(eye));
	vec3 normal = cross(sight,axis);
	float side = length(normal);
	normal = side < 0.001 ? vec3(1.,0.,0.) : normal/side;
	alignment = 1.0 - smoothstep(0.05,0.45,side);
	// Protect the silhouette at distance, with a cap so distant shots
	// don't become map markers. Fade before crossing the chase camera.
	float pixel = 2.0 * max(-eye.z,0.0) / (PROJECTION_MATRIX[1][1]*VIEWPORT_SIZE.y);
	float span = style == POWER ? 1.36 : (style == ICE ? 0.76 : 1.0);
	float scale = clamp(12.0*pixel,0.72,2.0) * span;
	visibility = smoothstep(1.5,5.0,-eye.z);
	if (head) {
		// The oncoming driver sees the nose, which hides the entire jet.
		// Carry the glint to the tip only for a near head-on view. Match
		// the dart's perspective scaling without changing its world path.
		if (style <= POWER) {
			float approach = smoothstep(0.86,0.98,dot(sight,axis));
			float width = clamp(13.0*pixel/body_scale,0.82,2.0);
			eye += axis * approach * body_scale * (0.08 + 1.69 * mix(1.0,width,0.52));
			scale *= 1.0 + 0.28 * approach;
		}
		vec2 p = UV * 2.0 - 1.0;
		eye.xy += p * scale * vec2(1.57,1.12);
		if (spent) { visibility = 0.0; }
	} else {
		// Collapsed history at spawn must not fan out into a false tail.
		if (travel < 0.001) { visibility = 0.0; }
		float t = UV.x;
		float spread = (0.83 + t*0.81) * (1.0 + 0.4*cooling);
		if (style == ICE) { spread *= 0.64 + 0.19*cos(t*57.0); }
		if (UV2.x > 0.5) {
			// Helical blue tracks break the end-on silhouette, even when
			// the car is driving straight at a locked target.
			float phase = t*9.42 + 0.65;
			float radius = smoothstep(0.0,0.22,t) * (1.06 - 0.46*t);
			vec3 orbit = normal*cos(phase) + cross(normal,axis)*sin(phase);
			eye += orbit * radius * scale * (UV2.x < 1.5 ? -1.0 : 1.0);
			spread = 0.235;
		}
		eye += normal * (UV.y*2.0 - 1.0) * spread * scale;
	}
	VERTEX = eye;
}

void fragment() {
	vec2 p = UV*2.0 - 1.0;
	float t = UV.x;
	float x = abs(p.y);
	vec3 tint = vec3(1.0,0.29,0.035);
	if (style == HOMING) { tint = vec3(0.055,0.42,1.0); }
	if (style == POWER) { tint = vec3(1.0,0.79,0.035); }
	if (style == ICE) { tint = vec3(0.01,0.83,1.0); }
	if (style == EMBER) { tint = vec3(1.0,0.11,0.025); }
	vec3 rim = tint * 0.25 + vec3(0.04,0.024,0.07);
	vec3 color;
	float alpha;
	if (UV2.x > 2.5) {
		// High luminance alone disappears against a white sky. Give the
		// burning centre a saturated shoulder and a dark falloff.
		float r = length(p*vec2(1.40,1.0));
		if (style == ICE) { r = abs(p.x)*1.7 + abs(p.y); }
		float flare = exp2(-abs(p.y)*32.0) * (1.0-smoothstep(0.16,0.99,abs(p.x)));
		color = mix(tint, rim, smoothstep(0.30,0.54,r));
		color = mix(color,vec3(1.8),1.0-smoothstep(0.13,0.32,r));
		color += tint * (flare*1.65+0.12);
		alpha = max(flare,1.0-smoothstep(0.34,0.58,r));
	} else if (UV2.x > 0.5) {
		color = mix(tint*1.3,vec3(0.62,1.0,1.35),1.0-smoothstep(0.0,0.56,x));
		alpha = (1.0-smoothstep(0.3,1.0,x))*(1.0-smoothstep(0.28,0.91,t+cooling));
	} else {
		float noise = texture(field,vec2(t*2.4+TIME*0.42,UV.y*0.4)).r;
		float age = t+cooling;
		float edge = x + (noise-0.5)*(0.12+0.84*t);
		float heat = 1.0-smoothstep(0.02,0.84,age);
		float width = mix(0.55,0.28,t);
		float pulse = 0.88 + 0.12*cos(49.0*t+TIME*13.0);
		float core = 1.0-smoothstep(0.04,width*pulse,edge);
		vec3 vapor = mix(vec3(0.17,0.16,0.22),vec3(0.9,0.84,0.8),noise);
		color = mix(mix(vapor,rim,heat),tint,core);
		color += vec3(1.45)*heat*(1.0-smoothstep(0.0,0.20,edge));
		alpha = (1.0-smoothstep(width*0.82,0.99,edge))*(1.0-smoothstep(0.14,1.0,age));
		alpha *= (0.67+0.33*heat)*(1.0-alignment*0.30);
	}
	if (!OUTPUT_IS_SRGB) { color *= color; }
	ALBEDO = color;
	ALPHA = alpha * visibility;
}
