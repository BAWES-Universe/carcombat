shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled;

float random_1d(float p) {
	p = fract(0.1031*p);
	p *= p+33.33;
	return fract(2.0*p*p);
}

float spark(float u, float phase) {
	float p = floor(u);
	return mix(random_1d(p+phase),random_1d(p+1.+phase),fract(u))-0.5;
}

void fragment() {
	float phase = floor(mod(TIME,16.0)*12.0+fract(MODEL_MATRIX[3].z))*43.0 + MODEL_MATRIX[3].z*93.1;
	float x = UV.x * 118.0;
	float shape = spark(x*0.32,phase)*0.6 + spark(x*1.2,phase)*0.21 + spark(x*4.5,phase)*0.13;
	float u = UV.y - 0.5;
	float line = abs(u-shape);
	float branch = abs(u-shape*0.7-spark(x*0.58,phase+73.0)*0.3);
	float aa = clamp(fwidth(u),0.006,0.08);
	float core = 1.0-smoothstep(0.009,0.01+aa,line);
	float glow = exp(-line*29.)+0.4*exp(-branch*70.);
	ALBEDO = vec3(0.05,0.43,1.0)*glow*0.88+vec3(0.65,0.93,1.25)*core;
	ALPHA = smoothstep(0.,0.08,min(UV.y,1.0-UV.y));
}
