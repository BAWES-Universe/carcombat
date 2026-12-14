// Centre-pivot irrigated lucerne. Drier strips have already been cut for
// hay. Keep the bed colour on the ground when the leaf cards fade away.
// Local coordinates and row spacing match WafraGreen._irrigation().
vec3 planted_field(vec2 plot_m, float grain, float moisture, float aa) {
	float r = length(plot_m);
	float row = floor((plot_m.y + 2.) * .25);
	float across = abs(plot_m.y - row * 4.);
	float noise = grain - .46;
	float edge = across + .52 * noise;
	float crop = 1. - smoothstep(.62-aa, 1.03+aa, edge);
	float wheel = abs(r - round(r / 20.) * 20.);
	float uncut = step(.5,abs(mod(row, 6.)-3.));
	uncut *= smoothstep(.37,1.34,wheel) * (1.-smoothstep(56.,59.,r));
	// Damp soil at the root, a raised sandy berm and shallow drying ruts.
	vec3 earth = mix(vec3(.284,.263,.214),vec3(.518,.477,.391),
			smoothstep(.5,1.83,edge + .21 * moisture));
	earth *= 1. - .29 * (1. - smoothstep(.12,.45+aa,abs(across - 1.49)));
	earth *= .79 + .21 * smoothstep(.2,.68+aa,wheel);
	vec3 green = mix(vec3(.156,.257,.142),vec3(.307,.394,.209),moisture);
	vec3 plant = mix(vec3(.386,.362,.235), green, uncut);
	return mix(earth,plant,crop * .95) * (.38 + 1.06*grain);
}
