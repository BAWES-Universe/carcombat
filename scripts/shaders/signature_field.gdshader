shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix;

// The cast uses an unbroken chalk rim, a narrowing second hand and raised
// Sadu diamonds. Only the payoffs travel. The warning always stays on the rim.
uniform vec3 ink : source_color;
uniform sampler2D turbulence : repeat_enable, filter_linear_mipmap;
uniform float phase : hint_range(0.0, 1.0);
uniform int shape;
uniform float repeat_count = 24.0;
uniform bool still;

float band(float x, float half_width) {
	return 1.0 - smoothstep(half_width, half_width + max(0.01, fwidth(x)), abs(x));
}

void fragment() {
	float t = still ? 0.0 : phase;
	float y = UV.y;
	float lane = UV.x * repeat_count;
	float a = UV.x * 6.2831853;
	float diamond = abs(fract(lane) - 0.5) * 2.0;
	vec3 paper = vec3(1.0, 0.97, 0.8);
	vec3 tone = ink;
	float f = 1.0;
	// Reuse the smoke atlas. Two advected layers break up the moving
	// crests rather than making a cylinder of repeating tongues.
	float eddy = 0.0;
	if (shape == 1 || shape == 3 || shape == 4) {
		vec2 uv = vec2(UV.x * 7.0, y * 0.36 - t * 0.6);
		float drift = texture(turbulence, uv).r;
		float detail = texture(turbulence, uv.yx * 3.0 + drift * 0.2 + t * 0.07).r;
		eddy = (drift - 0.5) * 1.45 + (detail - 0.5) * 0.65;
	}
	if (shape == 0) {
		// The inner, horizontal portion is tagged by a negative Y coordinate.
		if (y < 0.0) {
			float rim = 1.0 - smoothstep(0.04, 0.052, -y);
			float tick = band(y + 0.94 * (1.0 - phase), 0.015);
			float mark = band(y + 0.23 + diamond * 0.19, 0.044);
			tone = mix(ink, paper, max(mark, tick));
			f = rim * 0.88 + mark * 0.7 + tick * 0.66 + 0.08;
		} else {
			float thread = diamond + abs(y - 0.41) * 2.7;
			float weave = band(thread - 0.87, 0.09);
			float pin = 1.0 - smoothstep(0.37, 0.42, thread);
			float rail = band(abs(y - 0.39) - 0.365, 0.03);
			tone = mix(ink * (0.24 + phase * 0.32), paper, clamp(rail + pin, 0.0, 1.0));
			tone += ink * weave;
			f = 0.35 + weave * 0.8 + pin + rail;
		}
	} else if (shape == 1) {
		// Short red breakers and a white-hot foot on the Red Tide.
		float heat = 0.69 - y * 1.15 + eddy + 0.08 * sin(a * 17.0 + t * 5.0 + y * 4.1);
		tone = mix(vec3(0.15, 0.09, 0.11), vec3(0.87, 0.085, 0.012), smoothstep(-0.05, 0.14, heat));
		tone = mix(tone, vec3(1.34, 0.5, 0.032), smoothstep(0.18, 0.31, heat));
		tone = mix(tone, paper * 1.4, smoothstep(0.39, 0.7, heat));
		f = smoothstep(-0.23, 0.18, heat) * (1.0 - smoothstep(0.12, 0.99, y));
	} else if (shape == 2) {
		// Relays between the ice fins.
		float bolt = y - 0.38 + (diamond - 0.5) * 0.26 + sin(a * 37.0 + t * 9.0) * 0.085;
		float spark = band(bolt, 0.045);
		tone = mix(ink * 0.83, vec3(0.9, 1.3, 1.55), spark);
		f = spark + band(y - 0.1, 0.053) * 0.8 + 0.5 * (1.0 - smoothstep(0.0, 0.5, abs(bolt)));
	} else if (shape == 3) {
		// Wind tears a broad billow into low, narrow filaments.
		float curl = y - 0.48 + 0.18 * sin(a * 3.0 - t * 7.0) + 0.16 * sin(a * 5.0 - t * 3.0);
		float dust = 1.0 - smoothstep(0.01, 0.41, abs(curl + eddy * 0.42));
		float whip = band(curl + 0.13 + sin(a * 2.0 - t * 5.0) * 0.13, 0.012);
		tone = mix(vec3(0.54, 0.23, 0.075), paper, clamp(dust * 0.65 + whip + eddy, 0.0, 1.0));
		f = whip * 0.88 + dust * (0.64 + eddy) + band(curl - 0.19, 0.008);
		f *= 1.0 - smoothstep(0.39, 0.5, abs(y - 0.5));
	} else if (shape == 4) {
		// Green beads detach from pulled ropes of black condensate.
		float drip = y - 0.19 + 0.08 * cos(a * 19.0 + t * 4.0) - eddy * 0.52
			- pow(diamond, 7.0) * (0.22 + 0.21 * sin(a * 13.0));
		float bead = band(drip, 0.03);
		float rim = max(bead, band(y - 0.06, 0.035));
		tone = mix(vec3(0.018, 0.09, 0.025), ink * 1.3, max(rim, eddy + 0.14));
		f = 1.0 - smoothstep(0.0, 0.09, drip);
		f += smoothstep(0.39, 0.43, eddy) * (1.0 - smoothstep(0.47, 0.96, y));
	} else if (shape == 5) {
		// Stamped armor shutters.
		float cut = max(diamond, abs(y - 0.5) * 2.0) + abs(y - 0.5) * diamond * 0.27;
		float weld = band(cut - 0.84, 0.06);
		float seam = band(fract(lane * 4.0 + y) - 0.5, 0.17);
		tone = mix(vec3(0.07, 0.15, 0.2), ink * 1.28, weld + seam * step(0.61, y) * 0.75);
		f = 1.0 - smoothstep(0.90, 0.95, cut);
	} else if (shape == 7) {
		// Glint on the two faces of each cartwheeling shard.
		tone = mix(ink * 1.6, paper, COLOR.g * COLOR.g * 0.93) * COLOR.rgb;
	} else {
		// Runner's neon pink and turquoise chevrons.
		float road = abs(y - 0.5) * 0.55;
		float chase = fract(lane + road - t * 2.0);
		tone = mix(vec3(0.96, 0.025, 0.27), vec3(0.014, 0.91, 1.0), step(0.5, UV.x));
		tone = mix(tone, paper, band(chase - 0.51, 0.052));
		f = band(chase - 0.38, 0.24) * smoothstep(0.0, 0.14, y) * (1.0 - smoothstep(0.86, 1.0, y));
	}
	float fade = shape == 0 ? 1.0 - smoothstep(0.96, 1.0, phase) : 1.0 - smoothstep(0.48, 1.0, phase);
	ALBEDO = tone;
	ALPHA = clamp(f, 0.0, 1.0) * fade * smoothstep(0.55, 2.95, -VERTEX.z);
}
