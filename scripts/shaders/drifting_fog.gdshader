shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, skip_vertex_transform;

uniform sampler2D vapour : filter_linear_mipmap, repeat_enable;
uniform vec3 color : source_color;
uniform vec2 drift;
uniform float force;
varying vec2 st;
varying float alpha;

// Long, shallow banks in world space. Rotate only around vertical so the base
// stays on the road when a camera banks or a driver jumps.
void vertex() {
	vec2 origin = MODEL_MATRIX[3].xz;
	vec2 at = mod(origin + drift*TIME + 125.0,250.0)-125.0;
	vec2 axis = normalize(INV_VIEW_MATRIX[0].xz+vec2(0.0001));
	float w = INSTANCE_CUSTOM.x;
	vec3 p = vec3(0);
	p.xz = at + axis * VERTEX.x * (51.0+w*52.0);
	p.y = (VERTEX.y + 0.41)*(6.0 + w*7.5);
	st = vec2((p.x + p.z * 0.39)*0.037,p.y*0.058) - drift*TIME*vec2(0.025,0.007);
	float d = length(at - CAMERA_POSITION_WORLD.xz);
	alpha = force * smoothstep(7.0,26.0,d) * (1.0-smoothstep(100.0,124.0,max(abs(at.x),abs(at.y))));
	VERTEX = (VIEW_MATRIX * vec4(p,1.0)).xyz;
}
void fragment(){
	float edge = max(0.0, 1.0-length((UV-vec2(0.5,0.8))*vec2(2.04,1.33)));
	float billow = texture(vapour,st).r + 0.36 * texture(vapour,st*2.15-vec2(0.0,TIME*.04)).r;
	ALBEDO = color;
	ALPHA = alpha*edge*smoothstep(0.31,0.94,billow);
}
