shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, skip_vertex_transform;

uniform sampler2D turbulence : repeat_enable, filter_linear_mipmap;
uniform float radius;
uniform vec2 clock; // elapsed, seconds left
uniform vec3 drag;

varying vec2 phase;
varying float visibility;
varying float spark;

void vertex() {
	float t = clock.x;
	bool vehicle = radius == 0.0;
	phase = COLOR.rg;
	vec3 offset = VERTEX;
	vec3 center = MODEL_MATRIX[3].xyz;
	float lift = UV.y;
	float alpha = smoothstep(0.0, 0.43, clock.y);
	float size = 1.0;
	float root = phase.x * 6.28;
	float ripple = sin(t * 11.0 + root) * 0.10 + sin(t * 6.0 + root * 4.7) * 0.15;
	// When ignition reaches the outside of the pool the flames rear up
	// in a crown, then settle down into a lower, irregular loop.
	float progress = smoothstep(0.0, 0.36, t + 0.08 * phase.y);
	float surge = vehicle ? 0.0 : progress * (1.0 - smoothstep(0.31, 0.88, t));
	float wind = 0.18 + 0.21 * sin(t * 5.0 + root);
	if (vehicle) {
		offset = mat3(MODEL_MATRIX) * offset;
		// Flames at the corners of the silhouette can reach above the
		// wheel arches. Those crossing the cabin stay down by the sills.
		float side = smoothstep(0.51, 1.62, abs(dot(offset, INV_VIEW_MATRIX[0].xyz)));
		// A sharp catch at the sills when oil first hits. Rekindling the
		// same wake keeps its clock running so ticks never strobe.
		float catch_flame = 1.0 - smoothstep(0.08,0.46,t);
		surge = catch_flame * side * 0.68;
		size = mix(0.55, 1.0, side);
		alpha *= mix(0.48, 0.96, side) + 0.095 * sin(t * 10.3 + root);
	} else {
		offset *= radius * mix(0.17, 1.0, progress);
		offset.y = 0.052;
		offset = mat3(MODEL_MATRIX) * offset;
		// Keep the backlit skyline high and the near side low so cars
		// remain visible even from the shallow split-screen camera.
		vec3 view = CAMERA_POSITION_WORLD - center;
		float facing = dot(view.xz, offset.xz) / max(0.01, length(view.xz) * length(offset.xz));
		float near_side = smoothstep(-0.12, 0.86, facing);
		float interior = 1.0 - smoothstep(1.46, 3.18, abs(dot(offset, INV_VIEW_MATRIX[0].xyz)));
		float distant = smoothstep(12.0, 34.0, length(view));
		size *= 1.0 - 0.48 * interior * distant;
		size -= (0.50 + 0.18 * surge) * near_side;
		size = max(0.16, size);
		alpha *= (1.0 - 0.55 * near_side) * (1.0 - interior * (0.32 + distant * 0.25));
	}
	spark = step(UV2.y, 0.0);
	if (spark > 0.5) {
		float age = fract(t * (0.69 + 0.6 * phase.y) + phase.x);
		offset.y += (0.3 + age * (vehicle ? 2.05 : 4.1)) * size;
		offset += (drag * 1.8 + vec3(0.47 + wind, 0.0, 0.15)) * age;
		float flick = sin(t * 13.0 + 18.0 * root);
		offset += INV_VIEW_MATRIX[0].xyz * (0.1 * flick + 0.064 * lift * cos(t * 13.0 + 18.0 * root));
		alpha *= smoothstep(0.0, 0.16, age) * (1.0 - smoothstep(0.51, 1.0, age));
		offset.y += lift * -UV2.y * (0.9 + 0.4 * flick);
	} else {
		float height = size * (1.0 + surge * 0.89 + ripple) * (0.46 + 0.54 * alpha);
		offset.y += UV2.y * lift * height;
		offset += lift * (drag * (1.0 + surge) + vec3(wind, 0.0, 0.0));
	}
	vec3 eye = (VIEW_MATRIX * vec4(center + offset, 1.0)).xyz;
	visibility = alpha * smoothstep(1.5, 5.7, -eye.z);
	eye.x += (UV.x - 0.5) * UV2.x;
	VERTEX = eye;
}

void fragment() {
	vec2 p = vec2(UV.x * 2.0 - 1.0, UV.y);
	vec3 color;
	float alpha;
	if (spark > 0.5) {
		float heat = (1.0 - abs(p.x)) * smoothstep(0.0,0.78,p.y);
		color = mix(vec3(1.0,0.11,0.01),vec3(2.0,1.65,0.35),smoothstep(0.0,0.54,heat));
		alpha = smoothstep(0.0,0.23,heat) * (1.0 - smoothstep(0.76,1.0,p.y));
	} else {
		// Advect two scales at different rates. Warp the high frequencies
		// around the lower ones to tear thin ribbons off the rising flame.
		float t = clock.x * (0.86 + 0.46 * phase.y);
		vec2 uv = vec2(0.22 * p.x, 0.37 * p.y - 0.46 * t) + phase;
		float roll = texture(turbulence, uv).r - 0.5;
		float curl = texture(turbulence, uv * vec2(2.47,1.87) + vec2(0.21 * roll,0.18 * t)).r - 0.5;
		float turbulence_height = roll * 1.28 + curl * 0.7;
		float width = abs(p.x + (roll + curl * 0.3) * (0.28 + 0.71 * p.y));
		float fuel = 1.07 - 1.18 * p.y - width * 0.91 + turbulence_height;
		float rim = (1.0 - smoothstep(0.66,1.0,abs(p.x))) * (1.0 - smoothstep(0.78,1.0,p.y));
		float haze = smoothstep(-0.37,0.16,fuel);
		vec3 soot = vec3(0.21,0.105,0.113) * (0.82 + roll);
		color = mix(soot, vec3(0.97,0.093,0.009), smoothstep(-0.02,0.17,fuel));
		color = mix(color,vec3(1.48,0.51,0.025),smoothstep(0.12,0.48,fuel));
		color = mix(color,vec3(1.78,1.39,0.37),smoothstep(0.44,0.72,fuel));
		color = mix(color,vec3(1.89,1.7,1.1),smoothstep(0.8,1.14,fuel));
		alpha = rim * (0.38 * haze + 0.62 * smoothstep(0.03,0.18,fuel));
		alpha *= smoothstep(0.0,0.08,p.y);
	}
	if (!OUTPUT_IS_SRGB) { color *= color; }
	ALBEDO = color;
	ALPHA = alpha * visibility;
}
