shader_type spatial;

uniform sampler2D current : hint_normal,repeat_enable,filter_linear_mipmap;
varying vec3 shore;
void vertex(){
	shore=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
}
void fragment(){
	vec2 p=shore.xz;
	vec2 a=texture(current,p*vec2(0.031,0.064)+vec2(-0.024,0.027)*TIME).xy;
	vec2 b=texture(current,p.yx*vec2(0.063,0.026)+vec2(-0.003,0.035)*TIME).xy;
	vec2 ripple=a+b-1.0;
	vec3 n=normalize(vec3(ripple.x,2.2,ripple.y));
	float d=length(p);
	float ice=1.0-smoothstep(0.2,2.2,d-106.6+ripple.x*6.0);
	float fresnel=pow(1.0-clamp(dot(VIEW,NORMAL),0.0,1.0),3.0);
	vec3 c=mix(vec3(0.022,0.31,0.36),vec3(0.068,0.48,0.53),fresnel);
	if(!OUTPUT_IS_SRGB){c*=c;}
	ALBEDO=mix(c,vec3(0.55,0.76,0.76),ice*0.68);
	NORMAL=normalize(mat3(VIEW_MATRIX)*n);
	METALLIC=0.13;
	ROUGHNESS=0.17+0.4*ice;
}
