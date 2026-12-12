shader_type spatial;
render_mode world_vertex_coords;

uniform sampler2D grit : source_color, filter_linear_mipmap, repeat_enable;
varying vec3 wall;

float hash(vec2 p) {
	vec3 h = fract(p.xyx * vec3(0.1031,0.103,0.0973));
	h += dot(h,h.yzx + 33.33);
	return fract((h.x + h.y) * h.z);
}

void vertex() {
	vec3 p = MODEL_MATRIX[3].xyz;
	// Bounce from the front row to the back in a wave along each stand.
	if (abs(p.x) > 41.0 && abs(p.x) < 58.0 && length(MODEL_MATRIX[2].xyz) < 0.9 && p.y < 13.0) {
		float phase = hash(p.xz);
		float swell = max(sin(p.z * 0.22 + p.x * 0.16 - TIME * 2.8) - 0.45, 0.0);
		VERTEX.y += (0.19 + phase) * swell;
	}
	wall = VERTEX;
}

void fragment() {
	vec2 plane = vec2(wall.x + wall.z, wall.y);
	vec3 paint = COLOR.rgb;
	if (!OUTPUT_IS_SRGB) {
		paint = pow(paint, vec3(2.2));
	}
	float texture_luma = texture(grit, plane * 0.195).r;
	ALBEDO = paint * (0.82 + texture_luma * 0.6);
	ROUGHNESS = 0.54 + 0.21 * texture_luma;
	METALLIC = 0.16;
	// Individually lit suites across the harbour, no per-window geometry.
	if (length(wall.xz) > 114.0 && wall.y > 0.0) {
		vec2 cell = plane / vec2(1.72, 3.0);
		vec2 f = abs(fract(cell) - vec2(0.5));
		float n = hash(floor(cell));
		vec2 glass = vec2(1.0) - smoothstep(vec2(0.29, 0.15),vec2(0.42, 0.33),f);
		vec3 tint = mix(vec3(0.23,0.58,1.0),vec3(1.0,0.63,0.27),hash(floor(wall.xz / 15.0)));
		EMISSION = tint * glass.x * glass.y * smoothstep(0.42,0.92,n) * 1.9;
	}
}
