shader_type spatial;
render_mode blend_mix, unshaded, cull_disabled, depth_draw_never;

uniform sampler2D noise_map : repeat_enable, filter_linear_mipmap;
varying float phase;
void vertex() {
	// Each exhaust shares the same advection texture and a different starting phase.
	phase = MODEL_MATRIX[3].x * 0.03;
	vec3 center = MODEL_MATRIX[3].xyz;
	center.x += pow(1.-UV.y,1.55)*17.0;
	vec3 offset = mat3(INV_VIEW_MATRIX)*vec3(VERTEX.x * (1.5-UV.y),0.,0.);
	POSITION = PROJECTION_MATRIX*VIEW_MATRIX*vec4(center+offset+vec3(0.,VERTEX.y,0.),1.);
}

void fragment() {
	vec2 uv = UV + vec2(phase,TIME*0.053);
	float puff = texture(noise_map,uv*0.59).r;
	float gust = texture(noise_map,uv*0.93-vec2(TIME*0.017,0.)).r;
	float fog = smoothstep(0.37,0.80,puff*0.73+gust*0.53);
	float edge = 1.0-smoothstep(0.12,0.49,abs(UV.x-0.5)+(gust-0.5)*0.26);
	ALBEDO = vec3(0.84,0.9,0.92);
	ALPHA = fog*edge*smoothstep(0.,0.74,UV.y)*(1.0-smoothstep(0.90,1.0,UV.y))*0.56;
}
