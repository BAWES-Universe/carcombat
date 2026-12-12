shader_type spatial;

// The concrete is a scalar wear mask, kept in the same range on both renderers.
uniform sampler2D pavement : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D grain : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform bool plant = false;
varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float line(float dist, float width, float aa) {
	return 1.0 - smoothstep(width, width + aa, abs(dist));
}

void fragment() {
	vec2 p = world.xz;
	float aa = clamp(length(fwidth(p))*0.45, 0.005, 0.55);
	float grit = texture(pavement, p/7.3).r;
	float macro = texture(pavement, p/34.5 + 0.28).r;
	float weather = smoothstep(0.06, 0.45, grit + 0.5*macro);
	float radius = length(p);
	vec3 coat;
	float wet;
	vec2 spacing;
	if (plant) {
		// Dual amber edges around the spillway, caution stripes and four tank aprons.
		float drain = length(vec2(max(0.0, abs(p.x)-58.0), p.y));
		float tank = length(abs(p)-42.426);
		float lip = max(line(drain-18.4, 0.85, aa), line(tank-9.1, 0.6, aa));
		float stripe = smoothstep(0.43,0.56,fract((p.x+p.y)*0.54));
		float guide = max(line(tank-10.6,0.10,aa),line(drain-21.1,0.105,aa));
		guide = max(guide, line(abs(p.x)-3.2,0.12,aa) * step(24.0,abs(p.y)));
		float stripe_ring = line(radius-79.0,0.16,aa)*step(0.39,fract((p.x+p.y)*0.12));
		coat = mix(vec3(0.24,0.315,0.36),vec3(0.40,0.435,0.41),smoothstep(8.,17.,drain));
		coat = mix(coat, mix(vec3(0.045),vec3(1.0,0.60,0.035),stripe),lip*weather);
		coat = mix(coat,vec3(0.90,0.85,0.71),max(guide,stripe_ring)*weather);
		coat *= 0.48+0.52*smoothstep(6.7,10.0,tank);
		wet = smoothstep(0.42,0.63,macro + grit*0.34)*0.93;
		spacing = vec2(5.,4.);
	} else {
		// Eight-point stone inlay and a double promenade band.
		vec2 d = abs(p);
		float star = min(max(d.x,d.y),(d.x+d.y)*0.7071);
		float ring = max(line(radius-22.0,0.22,aa),line(radius-23.6,0.13,aa));
		float edge = max(line(star-14.3,0.20,aa),line(star-15.5,0.20,aa));
		float band = max(line(radius-71.0,1.55,aa),line(radius-74.3,0.34,aa));
		coat = mix(vec3(0.80,0.66,0.52),vec3(0.57,0.29,0.22),band);
		coat = mix(coat,vec3(0.16,0.37,0.42),max(line(star-15.0,0.75,aa),line(radius-22.8,0.9,aa)));
		coat = mix(coat,vec3(1.0,0.81,0.38),max(ring,edge));
		coat *= mix(0.72,1.0,smoothstep(2.6,5.5,length(p-vec2(0.,-38.))));
		wet = smoothstep(0.19,0.64,macro+grit*0.15)*0.53;
		spacing = vec2(1.6,0.8);
		p.x += mod(floor(p.y/spacing.y),2.0)*0.8;
	}
	vec2 seam = abs(fract(p/spacing + 0.5)-0.5)*spacing;
	float joint = line(min(seam.x,seam.y),0.016,aa) * (1.0-smoothstep(0.04,0.21,aa));
	vec2 tile = floor(p/spacing);
	float random = fract(52.982*fract(dot(tile,vec2(0.0671,0.00583))));
	if (!OUTPUT_IS_SRGB) {
		coat = pow(coat,vec3(1.85));
	}
	ALBEDO = coat * (0.9+0.17*random) * (0.20+0.93*grit+0.42*macro) * (1.0-joint*0.7) * (1.0-wet*0.26);
	ALBEDO *= 1.0-0.65*smoothstep(90.0,94.3,radius)*(1.0-smoothstep(94.3,98.0,radius));
	ROUGHNESS = 0.75 - 0.56*wet;
	METALLIC = 0.06 + 0.08*wet;
	// Heightfields have no tangent basis. Apply the sampled perturbation in world space.
	vec2 bump = texture(grain,world.xz/7.3).xy-0.5;
	NORMAL = normalize(NORMAL + mat3(VIEW_MATRIX)*vec3(bump.x,0.,-bump.y)*0.64);
}
