shader_type spatial;
render_mode cull_disabled;

// Material masks follow Wafra's world-metre farm survey. Only one surface
// pass covers sand, dry river gravel, crop rows and every paved lane.
#include "res://scripts/shaders/frontier_strata.gdshaderinc"

varying vec3 pos;

void vertex() {
	terrain_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float stroke(float d, float half_width, float aa) {
	return 1.0 - smoothstep(half_width - aa, half_width + aa, abs(d));
}

void fragment() {
	vec2 p = pos.xz;
	vec2 metres = abs(p);
	vec2 crossroad = min(metres, abs(metres - 480.0));
	vec2 acre = abs(metres - 480.0 * step(vec2(240.0), metres));
	float ringroad = abs(length(p) - 792.0);
	float road = min(ringroad, min(crossroad.x, crossroad.y)) + 30.0 * smoothstep(1060.,1090.,length(p));
	float along = crossroad.x < crossroad.y ? p.y : p.x;
	if (road == ringroad) {
		along = atan(p.y, p.x + 0.001) * 792.0;
	}
	vec3 mask = texture(survey,p/3072. + .5).rgb;
	vec3 aggregate = texture(grit,p*.21).rgb;
	float fine = aggregate.r;
	float ripple = texture(sand,dunes(p,mask.b)*.052).r;
	float dust = mask.b;
	vec3 n = normalize(terrain_normal);
	float wash = smoothstep(.27,.81,dust*.59 + ripple*.36 + fine*.18);
	vec3 dirt = mix(vec3(.81,.586,.366)*(.56+.58*ripple),aggregate*vec3(.98,1.08,1.18),wash);
	vec3 rock_bump;
	float strata = smoothstep(.061,.22,1.-n.y + (fine-.5)*.14 + (dust-.5)*.106);
	dirt = badlands(pos,n,dirt,strata,fine,dust,rock_bump);
	float heat = length(CAMERA_POSITION_WORLD - pos);
	float close = 1.0 - smoothstep(25.0,145.0,heat);
	float aa = min(1.0, max(fwidth(road),0.015));
	float angle = 0.5 + 0.5 * sin(p.x * 0.047 - p.y * 0.157 + 12.0 * dust);
	dirt *= 0.77 + 0.16 * angle + .16*dust;
	float field = stroke(acre.x - 61.0,39.0,1.2) * stroke(acre.y - 61.0,39.0,1.2);
	float pivot = length(metres - vec2(640,356));
	float bed = max(0.,1.0 - smoothstep(63.0, 65.0, pivot));
	float plot = max(field * step(0.0, sin(p.x / 152.79) * sin(p.y / 152.79)), bed);
	float rows = 0.5 + 0.5 * sin(mix(p.y, pivot, bed) * 3.14);
	vec3 leaves = mix(vec3(0.09,0.17,0.06),vec3(0.27,0.37,0.12),dust) * (0.78 + fine * 0.7);
	dirt = mix(dirt,leaves,plot * (0.92 - rows * close * 0.42));
	float yard = 1.0 - smoothstep(103.0,109.0,max(crossroad.x,crossroad.y));
	dirt = mix(dirt,vec3(0.52,0.45,0.35) * (0.61 + fine), yard * (1.0 - plot));
	float channel = smoothstep(2.0,8.0,-pos.y);
	float apron = 1.0 - smoothstep(10.0,14.0,road);
	vec3 gravel = mix(aggregate,texture(hardpan,p*.16).rgb,channel*.85) * vec3(.88,.92,.98);
	vec3 tarmac = texture(road_surface,p*.146).rgb * (.47 + .38*fine);
	tarmac *= 1.0 - 0.13*(stroke(road - 2.4,.81,.34) + stroke(road - 7.2,.77,.29));
	float paint = 1.0 - smoothstep(0.0,0.7,aa);
	float marker = stroke(road - 9.4,0.145,aa) + stroke(road - 5.1,0.103,aa) * step(5.0,mod(along,9.0));
	float yellow = stroke(road - 0.24,0.103,aa);
	float junction = smoothstep(10.0,12.0,max(crossroad.x,crossroad.y));
	junction *= smoothstep(10.0,12.0,max(ringroad,min(crossroad.x,crossroad.y)));
	tarmac = mix(tarmac,vec3(0.96,0.89,0.79),paint * marker * junction);
	tarmac = mix(tarmac,vec3(1.0,0.64,0.07),paint * yellow * junction);
	float asphalt = 1.0 - smoothstep(10.0-aa,10.1+aa,road + (ripple-0.5)*0.14);
	vec3 shade = mix(mix(dirt,gravel,apron),tarmac,asphalt);
	shade = mix(shade,gravel * (0.62 + dust * 0.66),channel);
	ALBEDO = desert_light(shade,p,mask);
	ROUGHNESS = mix(.92,.71,asphalt);
	SPECULAR = .14;
	NORMAL_MAP = mix(texture(bumps,p*.21,1.3).rgb,rock_bump,strata);
	NORMAL_MAP_DEPTH = (.133*close + .18*strata*close) * (1. - .83*max(asphalt,plot));
}
