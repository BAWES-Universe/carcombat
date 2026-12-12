shader_type spatial;
render_mode cull_disabled;

// Pendants flutter from their top selvedge. A coarse diamond and chevron
// repeat remains visible at racing speed while the thread fades at distance.
void vertex() {
	float t=UV.y*UV.y;
	vec3 p=MODEL_MATRIX[3].xyz;
	VERTEX.z += t*(0.13*sin(TIME*2.1+p.x+VERTEX.x*3.)+0.19*sin(TIME*1.6+p.z));
}
void fragment(){
	vec2 p=UV;
	float x=abs(p.x-0.5);
	float y=abs(fract(p.y*3.)-0.5);
	vec3 color=COLOR.rgb;
	float diamond=x*1.7+y*0.77;
	if(x<0.3) color=mix(color,vec3(0.15,0.06,0.07),0.62);
	if(abs(x-0.37)<0.014 || abs(x-0.45)<0.009 || abs(diamond-0.34)<0.05) color=vec3(1.,0.82,0.58);
	if(x<0.23 && diamond<0.215) color=vec3(0.98,0.41,0.08);
	if(x<0.1 && diamond<0.092) color=vec3(0.08,0.28,0.32);
	color*=1.0-0.23*sin(45.0*p.x)+0.07*sin(311.0*p.y)*(1.-smoothstep(0.003,0.009,fwidth(p.y)));
	if (!OUTPUT_IS_SRGB) {color=pow(color,vec3(2.2));}
	ALBEDO=color;
	EMISSION=color*0.37;
	ROUGHNESS=0.96;
}
