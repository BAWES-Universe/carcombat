// Baked planter ribs, irrigation flow, tyre tracks and three hay cuttings.
// Both presets use the same rows under the near leaves (see WafraGreen).
uniform sampler2D pivot : filter_linear_mipmap, repeat_disable;

vec3 planted_field(vec3 dirt, vec2 p, float grain, float moisture, out float plot) {
	vec2 q = abs(p) - vec2(640.,356.);
	plot = 1. - smoothstep(58.,63.,length(q) + 2.*moisture);
	vec2 uv = q/128. + .5;
	vec2 dx = dFdx(uv);
	vec2 dz = dFdy(uv);
	if (plot > 0.) {
		vec3 bed = textureGrad(pivot,uv,dx,dz).rgb;
		dirt = mix(dirt, bed*(.24 + .92*grain + .09*moisture), plot);
	}
	return dirt;
}
