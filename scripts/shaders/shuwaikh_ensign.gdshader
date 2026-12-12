shader_type spatial;
render_mode cull_disabled;

void vertex(){
	float t = TIME*3.1;
	VERTEX.z += UV.x * (sin(t-UV.x*6.6+UV.y*1.2)*0.54 + 0.18*sin(t*1.7-UV.x*11.0));
	VERTEX.y += UV.x * (0.26*cos(t-UV.x*6.0) -0.24);
}
void fragment(){
	float edge=min(UV.y,1.0-UV.y);
	vec3 c=UV.y<1.0/3.0 ? vec3(0.0,0.47,0.24) : (UV.y>2.0/3.0 ? vec3(0.78,0.05,0.19):vec3(0.98));
	if(UV.x<min(0.25,edge*0.75)){c=vec3(0.031);}
	if(!OUTPUT_IS_SRGB){c*=c;}
	ALBEDO=c;
	EMISSION=c*0.14;
	ROUGHNESS=0.82;
}
