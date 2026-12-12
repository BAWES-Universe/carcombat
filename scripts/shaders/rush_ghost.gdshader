shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never;

varying float altitude;
void vertex(){
	altitude=(MODEL_MATRIX * vec4(VERTEX,1.0)).y;
}
void fragment() {
	float edge=pow(1.0-abs(dot(NORMAL,VIEW)),2.4);
	float band=0.5+0.5*cos(altitude*115.0-TIME*4.0);
	ALBEDO=vec3(0.08,0.78,1.0)*(0.45+1.4*edge);
	ALPHA=0.07+0.12*band+edge*0.48;
}
