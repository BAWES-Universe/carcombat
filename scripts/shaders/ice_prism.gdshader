shader_type spatial;
render_mode unshaded, cull_disabled;

uniform float growth = 1.0;
uniform float thaw = 0.0;
varying vec3 triangle;
varying float apex;

void vertex() {
	// Each crystal in the shared mesh grows out of its own root.
	VERTEX = mix(vec3(UV.x, UV2.x, UV.y), VERTEX, smoothstep(UV2.y, UV2.y + 0.58, growth));
	triangle = COLOR.rgb;
	apex = COLOR.a;
}

void fragment() {
	// Screen-space facet edges, cold base, white tip and a traveling glint.
	vec3 distance_to_edge = triangle / max(fwidth(triangle), vec3(0.001));
	float edge = 1.0 - smoothstep(0.0, 0.65, min(min(distance_to_edge.x, distance_to_edge.y), distance_to_edge.z));
	float glint = pow(abs(dot(NORMAL, normalize(vec3(0.4, 0.64, 0.85)))), 18.0);
	float intensity = apex * 0.67 + 0.32 * abs(NORMAL.x + 0.55 * NORMAL.z);
	vec3 ice = mix(vec3(0.004, 0.075, 0.25), vec3(0.24, 0.84, 1.32), intensity);
	ALBEDO = ice + vec3(0.68, 1.0, 1.2) * (glint + edge * 0.74 + thaw * 0.68 + pow(apex, 5.0));
}
