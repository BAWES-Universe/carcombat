shader_type spatial;
render_mode cull_disabled, specular_disabled, diffuse_lambert;
// Laptop path. All long-range terrain shade + weathering is in the survey.
// One repeating close read for aggregate. Avoid triplanar, parallax, normal
// maps, anisotropy and per-fragment stone synthesis. Keep dynamic shadows.
uniform sampler2D survey : filter_linear_mipmap, repeat_disable;
uniform sampler2D grit : filter_linear_mipmap, repeat_enable;
uniform bool jal;
uniform bool viaduct = false;
varying vec3 world;
varying vec3 soil;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.)).xyz;
	float incline = 1. - NORMAL.y;
	float bed = .5+.5*sin(world.y*.39+world.x*.023+world.z*.041);
	vec3 rock = mix(vec3(.50,.36,.25), vec3(.76,.606,.429),bed);
	soil = mix(vec3(.63,.50,.35),rock,smoothstep(.02,.14,incline));
	if (jal) {
		soil = mix(soil,vec3(.777,.737,.622),smoothstep(5.,12.,-world.y));
	} else {
		soil = mix(soil,vec3(.457,.382,.314),smoothstep(1.,7.,-world.y));
	}
}

void fragment() {
	vec2 q = abs(world.xz);
	float radius = length(q);
	vec2 axes = jal ? q : min(q,abs(q - 480.));
	float axis = min(axes.x, axes.y);
	float ring = abs(radius - (jal ? 832. : 792.));
	float road = viaduct ? q.x : min(axis,ring);
	float aa = clamp(fwidth(road), .025, 1.);
	vec3 mask = texture(survey,world.xz/3072.+.5).rgb;
	float grain = texture(grit,world.xz*.206).r;
	float yard = max(axes.x, axes.y);
	vec3 base = soil;
	if (jal) {
		float diagonal = abs(q.x-q.y)*.7071;
		yard = min(yard,max(ring,min(diagonal,axis)));
		base *= 1. - .22*(1.-smoothstep(8.,14.,diagonal));
	} else {
		float plot = 1.-smoothstep(62.,65.,length(q-vec2(640.,356.))+mask.b);
		base = mix(base,vec3(.39,.30,.19),plot);
	}
	base = mix(base,vec3(.44,.357,.26),1.-smoothstep(89.,102.,yard + 7.*mask.b));
	base *= (.33+1.06*grain)*(.71+.45*mask.b);
	base *= 1.-.48*mask.r-.19*mask.g;
	if (road < 13. && (jal || world.y > -2.)) {
		float along = axes.x < axes.y ? q.y : q.x;
		if (road == ring && !viaduct) {
			along = atan(world.z,world.x+.001)*(jal ? 832. : 792.);
		}
		float crossing = min(max(axes.x,axes.y),max(ring,axis));
		float paint = (viaduct ? 1. : smoothstep(10.,13.,crossing))*(1.-aa);
		float edge = 1.-smoothstep(.15-aa,.15+aa,abs(road-9.4));
		edge += (1.-smoothstep(.11-aa,.11+aa,abs(road-5.)))*step(5.,mod(along,9.));
		float yellow = 1.-smoothstep(.103-aa,.103+aa,abs(road-.24));
		vec3 lane = vec3(.258,.244,.226)*(.45+.77*grain);
		lane = mix(lane,vec3(.96,.89,.79),paint*edge);
		lane = mix(lane,vec3(1.,.64,.07),paint*yellow);
		base = mix(base,lane,1.-smoothstep(10.-aa,10.1+aa,road));
	}
	ALBEDO = OUTPUT_IS_SRGB ? base : pow(base,vec3(2.2));
	ROUGHNESS = .92;
}
