shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never;

// Ash, ignition and open flame share a seamless noise field. Normalized particle
// age drives the distortion and cooling, including during pause and hit-stop.
uniform sampler2D turbulence : repeat_enable, filter_linear_mipmap;
uniform int phase = 0; // 0 = dust/smoke, 1 = detonation, 2 = sustained flame
varying vec4 motion;

void vertex() {
	float id = float(INSTANCE_ID);
	float scale = length(MODEL_MATRIX[0].xyz);
	vec3 origin = MODEL_MATRIX[3].xyz;
	motion = vec4(fract(vec2(0.75488, 0.56984) * id), INSTANCE_CUSTOM.y,
			smoothstep(0.35, 2.1, distance(origin, CAMERA_POSITION_WORLD)));
	// Preserve the size computed by the CPU particle ramp, but face this viewport.
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(
		vec4(INV_VIEW_MATRIX[0].xyz * scale, 0.0),
		vec4(INV_VIEW_MATRIX[1].xyz * scale, 0.0),
		vec4(INV_VIEW_MATRIX[2].xyz * scale, 0.0), vec4(origin, 1.0));
}

void fragment() {
	float t = motion.z;
	vec2 p = UV * 2.0 - 1.0;
	vec2 uv = p * vec2(0.21, 0.19) + motion.xy;
	vec2 drift = vec2(0.032, phase == 2 ? 0.53 : 0.23) * t;
	float eddy = texture(turbulence, uv + drift).r;
	float detail = texture(turbulence, uv.yx * 2.25 + drift.yx * 1.6 + eddy * 0.16).r;
	float n = (eddy - 0.5) * 1.35 + (detail - 0.5) * 0.65;
	float r = length(p);
	float density = 1.0 - r + n;
	float edge = 1.0 - smoothstep(0.68, 0.99, r);
	float opacity = smoothstep(-0.04, 0.52, density) * edge;
	float shade = clamp(0.8 - p.y * 0.32 + n, 0.36, 1.4);
	vec3 color = COLOR.rgb * shade;
	if (phase > 0) {
		// A hot interior shines through the turbulent boundary. Cool the billow
		// from the outside in, with delayed ignition in a few secondary plumes.
		float heat = 1.035 + n * 1.05 - r * 0.57 - (1.5 + 0.37 * motion.x) * t;
		if (phase == 2) {
			// The base curls into pointed tongues. The upper flame breaks
			// apart as the particle rises, leaving hot flecks above the roof.
			float tip = smoothstep(-0.45, 0.89, -p.y);
			float width = abs(p.x + (detail - 0.5) * 0.74 * tip);
			heat = 0.94 + n * 1.29 + p.y * 0.33 - 0.81 * t - width * 0.47;
			opacity *= smoothstep(-0.06, 0.21, heat) * (1.0 - smoothstep(0.36, 0.8, width + tip * 0.34));
		}
		vec3 ash = mix(vec3(0.086, 0.069, 0.083), vec3(0.42, 0.36, 0.31),
				smoothstep(0.5, 1.52, shade));
		vec3 red = vec3(0.8, 0.155, 0.018);
		vec3 amber = vec3(1.36, 0.55, 0.043);
		vec3 white = vec3(2.17, 1.51, 0.6);
		// Carry the equipment colour through ignition. Hot smoke always
		// cools to the same charcoal, regardless of the source.
		if (phase == 1 && COLOR.b > COLOR.r) {
			red = vec3(0.065, 0.19, 0.82);
			amber = vec3(0.12, 0.71, 1.51);
			white = vec3(1.16, 1.74, 2.22);
		} else if (phase == 1 && COLOR.g > 0.66 && COLOR.b < 0.28) {
			red = vec3(0.91, 0.28, 0.008);
			amber = vec3(1.35, 0.83, 0.061);
		}
		color = mix(ash, red, smoothstep(-0.06, 0.21, heat));
		color = mix(color, amber, smoothstep(0.17, 0.52, heat));
		color = mix(color, white, smoothstep(0.48, 0.91, heat));
		if (!OUTPUT_IS_SRGB) {
			color *= color;
		}
	}
	ALBEDO = color;
	ALPHA = opacity * COLOR.a * motion.w;
}
