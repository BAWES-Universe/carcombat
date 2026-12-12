shader_type spatial;

uniform sampler2D grain : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform bool brine = false;
varying vec3 world;

void vertex() { world = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz; }

void fragment() {
	vec2 p = world.xz;
	vec2 a = texture(grain, p*vec2(0.031,0.108)+vec2(0.019,0.017)*TIME).xy;
	vec2 b = texture(grain, p.yx*vec2(0.074,0.061)-vec2(0.006,0.021)*TIME).xy;
	vec2 swell = a+b-1.0;
	float edge = brine ? abs(p.y)-5.2 : 101.3-p.y;
	float foam = smoothstep(0.69,1.25,edge+swell.x*3.1);
	vec3 n = normalize(vec3(swell.x,2.2,swell.y));
	float falloff = pow(1.0 - clamp(dot(VIEW,NORMAL),0.,1.),4.);
	vec3 deep = brine ? vec3(0.02,0.24,0.30) : vec3(0.02,0.32,0.40);
	vec3 shade = mix(deep, vec3(0.56,0.74,0.78),falloff*0.48);
	if (!OUTPUT_IS_SRGB) { shade *= shade; }
	ALBEDO = mix(shade, vec3(0.63,0.81,0.85),foam);
	ROUGHNESS = 0.21+foam*0.51;
	METALLIC = 0.25;
	NORMAL = normalize(mat3(VIEW_MATRIX)*n);
}
