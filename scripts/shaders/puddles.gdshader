shader_type spatial;
render_mode cull_disabled, depth_draw_never;
uniform sampler2D surface : filter_linear_mipmap, repeat_enable;
uniform sampler2D shelter : filter_nearest, repeat_disable;
uniform float diameter;
uniform float rain;
varying vec3 world;
void vertex(){
	world=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
}
void fragment(){
	vec2 p=world.xz;
	float d=length(CAMERA_POSITION_WORLD-world);
	float roof=texture(shelter,p/diameter+0.5).x;
	float wet = texture(surface,p*0.042).x+0.29*texture(surface,p*0.29).x;
	float opacity = smoothstep(0.63,0.78,wet)*(1.0-smoothstep(22.0,38.0,d));
	if(roof > 0.01 || opacity<0.01) discard;
	// One independently timed impact per half-metre, with an expanding wake.
	vec2 patch_id = floor(p*2.0);
	float offset = fract(sin(dot(patch_id,vec2(127.1,311.7)))*4727.53);
	vec2 v = fract(p*2.0)-vec2(0.35+offset*0.3,0.5);
	float t=fract(TIME*(1.35+offset*0.8)+offset*17.0);
	float r=length(v)-0.33*t;
	float crest=exp(-abs(r)*39.0)*(1.0-t)*(1.0-smoothstep(9.0,21.0,d));
	float rim=pow(1.0-abs(dot(NORMAL,VIEW)),3.0);
	NORMAL=normalize(NORMAL + mat3(VIEW_MATRIX)*vec3(v.x,0.0,v.y)*crest*2.8);
	ALBEDO=vec3(0.036,0.056,0.085);
	METALLIC=0.44;
	ROUGHNESS=0.13+0.27*crest;
	EMISSION=vec3(0.28,0.44,0.58)*(rim*.39+crest*.92);
	ALPHA=opacity*rain*0.78;
}
