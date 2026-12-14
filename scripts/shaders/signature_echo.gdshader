shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix;

// A spent cast has an airborne tail. Never redraw a danger ring or
// paint a second hit across the ground. Phase comes from the paused
// scene, independent of driver physics and the authoritative cast.
uniform int kit;
uniform float reach;
uniform float phase;
uniform sampler2D turbulence : repeat_enable, filter_linear_mipmap;
varying float fade;
varying vec3 edge;
varying float grain;

void vertex() {
	float i = UV2.x;
	float seed = UV2.y;
	float line = UV.y * 2.0 - 1.0;
	float delay = seed * 0.29;
	float t = clamp((phase - delay) / (1.0 - delay), 0.0, 1.0);
	float trail = kit == 3 || kit == 6 ? 0.52 : 0.33;
	float u = clamp(t * (1.0 + trail) - (1.0 - UV.x) * trail, 0.0, 1.0);
	float arc = u * (1.0 - u) * 4.0;
	float a = i * (TAU / 18.0);
	float r = 1.6 + u * (reach - 1.6);
	float h = 0.0;
	float w = 0.0;
	float lean = 0.0;
	// Six families of paths. The two guards use car-local space.
	if (kit == 1) {
		// Red Tide throws a fan of molten drops. Short, dense plumes
		// shed into high ballistic arcs and break up on the descent.
		h = 0.30 + (3.2 + seed * 4.6) * arc - 0.58 * u;
		r *= 0.67 + 0.33 * fract(3.1 * seed);
		a += arc * mix(-0.23, 0.22, seed);
		w = 0.21 + 0.29 * (1.0 - u);
		lean = sin(a * 7.0);
		edge = mix(vec3(0.84, 0.046, 0.009), vec3(1.2, 0.28, 0.015), seed);
	} else if (kit == 2) {
		// Whiteout splits overhead in paired angular forks.
		float fork = mod(i, 2.0);
		a = floor(i * 0.5) * (TAU / 9.0) + 0.29 * fork * arc;
		h = 0.12 + u * (3.1 + seed * 5.0);
		r = reach * (0.84 - 0.4 * u + fork * 0.36 * u);
		float split = sin(floor(u * 9.0) * 3.88 + a) * arc;
		r += split * 0.65;
		a += split * 0.074;
		w = 0.28 - 0.17 * u;
		lean = 0.56;
		edge = mix(vec3(0.07, 0.32, 0.91), vec3(0.13, 1.1, 1.2), seed);
	} else if (kit == 3) {
		// Sirocco. Three winds lift together, each comb separating
		// into six individual ribbons at the top of the rotating column.
		a = floor(i / 6.0) * (TAU / 3.0) + u * 4.1 + seed * (0.13 + u * 0.46);
		r = 3.3 + reach * 0.47 * u + seed * 1.82;
		h = 0.2 + u * (3.85 + 3.38 * seed) + 0.44 * sin(a * 3.0);
		w = 0.13 + 0.48 * seed;
		lean = 2.7;
		edge = mix(vec3(0.68, 0.27, 0.069), vec3(1.0, 0.77, 0.43), seed);
	} else if (kit == 4) {
		// Black Rain curls back towards the origin like oil in water.
		a -= u * u * 5.6;
		r = (1.0 - u) * reach * 0.77 + 1.4;
		h = 0.34 + arc * (1.54 + seed * 3.29) + 0.38 * sin(a * 3.0);
		w = 0.23 + 0.14 * seed;
		lean = 1.28;
		edge = mix(vec3(0.011, 0.096, 0.09), vec3(0.33, 0.88, 0.037), seed);
	} else if (kit == 5) {
		// Drydock. Hot seams throw branching fans from the sills.
		r = 1.05 + u * (1.37 + 2.6 * seed);
		h = 0.47 + arc * (0.74 + seed * 1.66) - u;
		w = 0.10;
		lean = 0.46;
		edge = mix(vec3(0.27, 0.65, 0.49), vec3(1.32, 0.42, 0.065), u);
	}
	vec2 radial = vec2(sin(a), cos(a));
	vec3 axis = normalize(vec3(radial.y, lean, -radial.x));
	vec3 path = vec3(r * radial.x, h, r * radial.y);
	if (kit == 6) {
		// Ghost Run. Counter-twisted, two-tone exhaust fans split at
		// the diffuser. Keep the rear window and the aiming bore open.
		float side = mod(i, 2.0) * 2.0 - 1.0;
		float spin = u * 6.9 + 0.3 * i;
		path = vec3(side * (1.0 + u * 2.2 + arc * 0.34 * cos(spin)),
			0.12 + arc * 0.61 * sin(spin) + u * 0.67, 1.72 + u * 5.93);
		axis = normalize(vec3(side * cos(spin), sin(spin), 0.0));
		w = 0.08 + 0.11 * seed;
		edge = side > 0.0 ? vec3(0.04, 0.82, 1.3) : vec3(1.24, 0.003, 0.26);
	}
	VERTEX = path + axis * line * w * smoothstep(0.0, 0.13, arc);
	fade = smoothstep(0.0, 0.09, t) * (1.0 - smoothstep(0.68, 1.0, t));
	grain = seed * 2.8;
}

void fragment() {
	// Shape each band with one sample from the existing combustion atlas.
	float noise = texture(turbulence, vec2(UV.x * 1.4 - phase, 0.14 * UV.y + grain)).r;
	float d = abs(UV.y * 2.0 - 1.0);
	float head = smoothstep(0.76, 0.95, UV.x);
	float core = 1.0 - smoothstep(0.055, 0.34, d);
	float tail = smoothstep(0.0, 0.78, UV.x) * (1.0 - smoothstep(0.96, 1.0, UV.x));
	float thread = smoothstep(0.08, 0.79, noise + head * 0.33 - 0.52 * d);
	float mist = kit == 3 ? 0.44 : 1.0;
	float shine = core * (0.5 + 0.47 * head) * (kit == 3 ? 0.34 : 1.0);
	vec3 light = kit == 2 || kit == 6 ? vec3(1.22, 1.57, 1.88) : vec3(1.62, 1.34, 0.63);
	ALBEDO = mix(edge * (noise + 0.51), light, shine);
	ALPHA = min(1.0, 1.43 * thread + core * 0.35) * mist * tail * fade * smoothstep(1.8, 4.9, -VERTEX.z);
}
