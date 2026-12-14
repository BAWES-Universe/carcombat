shader_type spatial;
render_mode cull_disabled, specular_disabled, diffuse_lambert;
// Laptop path. All long-range terrain shade + weathering is in the survey.
// One repeating close read for aggregate. Avoid triplanar, parallax, normal
// maps, anisotropy and per-fragment stone synthesis. Keep dynamic shadows.
#include "res://scripts/shaders/wafra_pivot.gdshaderinc"

uniform sampler2D survey : filter_linear_mipmap, repeat_disable;
uniform sampler2D grit : filter_linear_mipmap, repeat_enable;
uniform sampler2D shale : filter_linear_mipmap, repeat_enable;
uniform bool jal;
uniform bool viaduct = false;
varying vec3 world;
varying vec3 soil;
varying float rock_face;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.)).xyz;
	float incline = 1. - NORMAL.y;
	rock_face = smoothstep(.025,.15,incline);
	soil = vec3(.63,.50,.35);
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
	float detail = 1.-smoothstep(.095,.54,fwidth(world.x) + fwidth(world.z));
	grain = mix(.58,grain,.24+.76*detail);
	float yard = max(axes.x, axes.y);
	vec3 base = soil;
	if (jal) {
		float diagonal = abs(q.x-q.y)*.7071;
		yard = min(yard,max(ring,min(diagonal,axis)));
		// A single oblique projection follows the radial roads, including
		// the diagonals. No triplanar or normal-map cost on this tier.
		vec2 bank = vec2(q.x*.01+q.y*.006,(-world.y+world.z*.078+world.x*.032)/74.);
		vec2 dx = dFdx(bank);
		vec2 dz = dFdy(bank);
		if (rock_face > .0 && !viaduct) {
			vec3 bed = textureGrad(shale,bank,dx,dz).rgb;
			vec3 rock = vec3(.64,.51,.37) + bed.b*vec3(.2,.21,.2) - bed.g*vec3(.065,.13,.14);
			base = mix(base,rock*clamp(1.+3.2*(bed.r-.696),.36,1.35),rock_face);
		}
		base *= 1. - .22*(1.-smoothstep(8.,14.,diagonal));
	}
	base = mix(base,vec3(.44,.357,.26),1.-smoothstep(89.,102.,yard + 7.*mask.b));
	base *= (.33+1.06*grain)*(.71+.45*mask.b);
	if (!jal) {
		vec2 plot_m = q - vec2(640.,356.);
		float plot = 1. - smoothstep(60.,65.,length(plot_m) + 2. * mask.b);
		if (plot > 0.) {
			base = mix(base, planted_field(plot_m,grain,mask.b,aa), plot);
		}
	}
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
