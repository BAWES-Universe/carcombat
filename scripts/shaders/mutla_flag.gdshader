shader_type spatial;
render_mode cull_disabled;
// Free end lags behind the hoist. Equal bands, quarter-length black trapezoid.
void vertex(){
	float u = UV.x;
	float ripple = TIME*3.8 - u*8.5 + UV.y*0.88;
	VERTEX.z += u*(0.91*sin(ripple)+0.19*sin(ripple*2.2));
	VERTEX.y += u*(0.22*cos(ripple)+0.16*sin(TIME*4.9-u*11.0)-0.37);
}
void fragment(){
	vec3 cloth = vec3(0.95,0.93,0.89);
	if(UV.y < 1.0/3.0) cloth=vec3(0.004,0.25,0.075);
	if(UV.y > 2.0/3.0) cloth=vec3(0.61,0.005,0.044);
	if(UV.x < min(0.25,0.75*min(UV.y,1.0-UV.y))) cloth=vec3(0.006,0.006,0.008);
	ALBEDO=OUTPUT_IS_SRGB ? sqrt(cloth) : cloth;
	ROUGHNESS=0.84;
}
