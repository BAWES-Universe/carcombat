shader_type spatial;
render_mode cull_disabled;
#include "res://scripts/shaders/frontier_strata.gdshaderinc"

uniform bool viaduct = false;
varying vec3 p;
varying float slope;

void vertex() {
	TANGENT = normalize(vec3(NORMAL.y, -NORMAL.x, 0.));
	BINORMAL = cross(NORMAL,TANGENT);
	terrain_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	slope = 1.0 - NORMAL.y;
}

float stripe(float d, float width, float aa) {
	return 1.0 - smoothstep(width - aa, width + aa, abs(d));
}

void fragment() {
	vec2 q = abs(p.xz);
	float axis = min(q.x,q.y);
	float radius = length(q);
	float loop = abs(radius - 832.);
	float road = viaduct ? q.x : min(axis,loop);
	float trail = abs(q.x - q.y) * 0.7071;
	float aa = clamp(fwidth(road),0.018,1.2);
	float closeup = 1. - smoothstep(25.,130.,distance(CAMERA_POSITION_WORLD,p));
	vec3 n = normalize(terrain_normal);
	vec3 mask = texture(survey, p.xz/3072. + .5).rgb;
	// Broad swept dunes interrupt the regular grid of gravel.
	vec2 dune = dunes(p.xz,mask.b);
	vec2 stone_uv = mix(p.xz,dune,.45)*.21 + mask.b*1.2;
	vec3 aggregate = aggregate_sample(stone_uv,closeup);
	float grain = aggregate.r;
	float ripples = texture(sand,dune*.057).r;
	float dust = mask.b;
	float gravel_mix = smoothstep(.36,.75,grain*.37 + ripples*.24 + dust*.62 + slope);
	vec3 dirt = mix(vec3(.626,.497,.366)*(.59 + .56*ripples),aggregate*vec3(.88,1.,1.16),gravel_mix);
	vec3 rock_bump;
	float strata = smoothstep(.032,.134,slope + (grain-.59)*.123 + (dust-.5)*.082);
	dirt *= .73 + .30*dust + .13*smoothstep(.11,.63,grain-.24*ripples);
	dirt = badlands(p,n,dirt,strata,dust,rock_bump);
	float tidal = smoothstep(5.,12.,-p.y);
	vec2 dx = dFdx(p.xz);
	vec2 dz = dFdy(p.xz);
	if (tidal > .0) {
		vec3 salt = textureGrad(hardpan,p.xz*.121,dx*.121,dz*.121).rgb;
		vec3 pan = mix(vec3(.47,.47,.423),vec3(.92,.89,.76),smoothstep(.2,.61,dust+.22*grain));
		dirt = mix(dirt,pan*(.25+1.29*salt.r), tidal);
		dirt *= 1. - tidal * .19 * smoothstep(.15,.56,dust);
	}
	// Aggregate aprons under the radial villages, tyre-worn service lanes
	// and salt-crusted concrete at the southwest works. Single material pass.
	float yard = min(max(q.x,q.y),max(loop,min(axis,trail)));
	float court = 1.-smoothstep(84.,97.,yard + 5.*dust);
	float industrial = smoothstep(450.,550.,min(p.z,-p.x));
	vec2 joints = abs(mod(q+3.,6.)-3.);
	float seam = stripe(min(joints.x,joints.y),.035,.019);
	vec3 paving_mix = mix(vec3(.388,.347,.31),vec3(.64,.647,.628),industrial);
	paving_mix *= (.44+.78*grain+.11*ripples) * (1.-.43*seam*closeup);
	dirt = mix(dirt,paving_mix, court * (p.z < -450. && q.x > 400. ? .38 : .92));
	float shoulder = stripe(road-11.2, 1.3,.35);
	dirt = mix(dirt,vec3(.31,.255,.202)*(.56+grain),shoulder*.74);
	float gravel = 1. - smoothstep(9.,15.,trail + 3.*dust);
	dirt = mix(dirt,vec3(.666,.508,.337)*(.25 + .58*ripples + .49*grain),gravel);
	float tracks = stripe(trail - 2., .52,.25) + stripe(trail - 4., .52,.25);
	dirt *= 1. - .21*tracks*closeup;
	float paving = 1.-smoothstep(10.-aa,10.1+aa,road+0.15*(grain-.5));
	vec3 shade = dirt;
	if (paving > .0) {
		vec3 asphalt = textureGrad(road_surface,p.xz*.146,dx*.146,dz*.146).rgb * (.54 + .32 * grain);
		asphalt *= 1. - .16*(stripe(road - 2.3,.8,.45) + stripe(road - 7.,.8,.45));
		float along = q.x < q.y ? q.y : q.x;
		if (road == loop) { along = atan(p.z,p.x+.0001)*832.; }
		float junction = viaduct ? 1. : smoothstep(11.,13.,min(max(q.x,q.y),max(loop,axis)));
		float paint = junction * (1.-smoothstep(.0,.8,aa));
		float edge = stripe(road-9.4,.16,aa) + stripe(road-4.85,.11,aa)*step(6.,mod(along,10.));
		asphalt = mix(asphalt, vec3(.96,.89,.77),edge*paint);
		asphalt = mix(asphalt, vec3(1.,.67,.08),stripe(road-.24,.10,aa)*paint);
		shade = mix(dirt,asphalt,paving*(1.-smoothstep(1390.,1415.,radius)));
	}
	if (viaduct && slope > .55) {
		shade = vec3(.64,.58,.54) * (.61 + .71*grain);
	}
	ALBEDO = desert_light(shade, viaduct ? vec3(.0,.0,.56) : mask);
	ROUGHNESS = .91 - .22*paving - .28*tidal;
	SPECULAR = .14;
	NORMAL_MAP = mix(texture(bumps,stone_uv,1.3).rgb,rock_bump,strata);
	NORMAL_MAP_DEPTH = (.16*closeup + .32*strata*closeup) * (1. - .83*paving);
}
