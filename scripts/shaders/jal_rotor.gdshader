shader_type spatial;
render_mode world_vertex_coords;
// Rotate the multi-mesh's world position about its hub. All instances use
// the same clock so blades stay aligned even in two simultaneous viewports.
uniform vec3 hub;
varying vec3 paint;
void vertex() {
	paint = (INSTANCE_ID % 4 == 3) ? vec3(0.93,0.10,0.02) : vec3(0.96,0.91,0.81);
	float phase = TIME * 0.75;
	mat2 spin = mat2(vec2(cos(phase),sin(phase)), vec2(-sin(phase),cos(phase)));
	VERTEX.xy = spin * (VERTEX.xy - hub.xy) + hub.xy;
	NORMAL.xy = spin * NORMAL.xy;
}
void fragment() {
	ALBEDO = paint;
}
