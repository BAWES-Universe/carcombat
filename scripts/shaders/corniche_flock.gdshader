shader_type spatial;
render_mode unshaded, cull_disabled;

// Local +Z points along the bill. Each bird banks into its own elliptical orbit.
void vertex() {
	float id = UV.x;
	float t = TIME * 0.218 + id*0.136 + floor(id/6.)*2.34;
	float beat = TIME*(11.+sin(id)) + id*2.6;
	vec2 radius = vec2(49.0,29.0) + sin(id*5.17)*5.0;
	vec2 forward = normalize(vec2(cos(t),-sin(t))*radius);
	vec2 wing = vec2(-forward.y,forward.x);
	float glide = smoothstep(0.2,0.55,sin(TIME + id));
	VERTEX.y += abs(VERTEX.x)*mix(0.16,0.63*sin(beat),glide) - VERTEX.x*0.25;
	VERTEX.y += sin(1.88*t + id)*2.8 + sin(id*3.4)*2.8;
	VERTEX.xz = vec2(sin(t),cos(t))*radius + wing*VERTEX.x + forward*VERTEX.z;
}

void fragment() {
	ALBEDO = vec3(0.07,0.045,0.041);
}
