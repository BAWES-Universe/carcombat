shader_type spatial;
render_mode cull_disabled;

// Material masks follow Wafra's world-metre farm survey. Only one surface
// pass covers sand, dry river gravel, crop rows and every paved lane.
#include "res://scripts/shaders/frontier_strata.gdshaderinc"

#include "res://scripts/shaders/wafra_pivot.gdshaderinc"

varying vec3 pos;

void vertex() {
	TANGENT = normalize(vec3(NORMAL.y, -NORMAL.x, 0.));
	BINORMAL = cross(NORMAL,TANGENT);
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
	float ringroad = abs(length(p) - 792.0);
	float road = min(ringroad, min(crossroad.x, crossroad.y)) + 30.0 * smoothstep(1060.,1090.,length(p));
	vec3 mask = texture(survey,p/3072. + .5).rgb;
	vec2 dune = dunes(p,mask.b);
	vec2 stone_uv = mix(p,dune,.45)*.21;
	float close = 1.0 - smoothstep(25.0,145.0,length(CAMERA_POSITION_WORLD - pos));
	vec3 aggregate = aggregate_sample(stone_uv,close);
	float fine = aggregate.r;
	float ripple = texture(sand,dune*.052).r;
	float dust = mask.b;
	vec3 n = normalize(terrain_normal);
	float wash = smoothstep(.27,.81,dust*.59 + ripple*.36 + fine*.18);
	vec3 dirt = mix(vec3(.81,.586,.366)*(.56+.58*ripple),aggregate*vec3(.98,1.08,1.18),wash);
	vec3 rock_bump;
	float strata = smoothstep(.061,.22,1.-n.y + (fine-.5)*.14 + (dust-.5)*.106);
	dirt = badlands(pos,n,dirt,strata,dust,rock_bump);
	float aa = min(1.0, max(fwidth(road),0.015));
	float angle = 0.5 + 0.5 * sin(p.x * 0.047 - p.y * 0.157 + 12.0 * dust);
	dirt *= 0.77 + 0.16 * angle + .16*dust;
	vec2 plot_m = metres - vec2(640.,356.);
	float plot = 1. - smoothstep(60.,65.,length(plot_m) + 2. * dust);
	if (plot > 0.) {
		dirt = mix(dirt, planted_field(plot_m, fine, dust, aa), plot);
	}
	float yard = 1.0 - smoothstep(103.0,109.0,max(crossroad.x,crossroad.y));
	vec2 patch_uv = p*.037 + mask.b*.54;
	vec2 patch_x = dFdx(patch_uv);
	vec2 patch_z = dFdy(patch_uv);
	if (yard > .0) {
		// Scale the clods up in packed courtyards. A harrow has left
		// alternating dry stripes and compacted tyre tracks down the alleys.
		float grit_patch = textureGrad(hardpan,patch_uv,patch_x,patch_z).r;
		float packed = smoothstep(.24,.71,grit_patch * .69 + .48*ripple + .44*dust - .21);
		vec3 loam = mix(vec3(.346,.254,.168),vec3(.57,.467,.332),packed);
		float track = abs(mod(p.x + 3.5, 15.)-7.5);
		float tyres = stroke(track-1.0,.225,.12+.48*aa);
		float orchard = 1.-smoothstep(98.,113.,max(abs(p.x+480.),abs(p.y)));
		loam *= (.25 + .92*fine + .42*grit_patch) * (1. - .18*tyres*orchard*close);
		dirt = mix(dirt,loam, yard * (1.0 - plot));
	}
	float channel = smoothstep(2.0,8.0,-pos.y);
	float apron = 1.0 - smoothstep(10.0,14.0,road);
	vec2 dx = dFdx(p);
	vec2 dz = dFdy(p);
	vec3 gravel = aggregate;
	if (channel > .0) {
		gravel = mix(gravel,textureGrad(hardpan,p*.16,dx*.16,dz*.16).rgb,channel*.85);
	}
	gravel *= vec3(.88,.92,.98);
	vec3 shade = mix(dirt,gravel,apron);
	float asphalt = 1.0 - smoothstep(10.0-aa,10.1+aa,road + (ripple-0.5)*0.14);
	if (asphalt > .0) {
		float along = crossroad.x < crossroad.y ? p.y : p.x;
		if (road == ringroad) {
			along = atan(p.y, p.x + 0.001) * 792.0;
		}
		vec3 tarmac = textureGrad(road_surface,p*.146,dx*.146,dz*.146).rgb * (.47 + .38*fine);
		tarmac *= 1.0 - 0.13*(stroke(road - 2.4,.81,.34) + stroke(road - 7.2,.77,.29));
		float paint = 1.0 - smoothstep(0.0,0.7,aa);
		float marker = stroke(road - 9.4,0.145,aa) + stroke(road - 5.1,0.103,aa) * step(5.0,mod(along,9.0));
		float yellow = stroke(road - 0.24,0.103,aa);
		float junction = smoothstep(10.0,12.0,max(crossroad.x,crossroad.y));
		junction *= smoothstep(10.0,12.0,max(ringroad,min(crossroad.x,crossroad.y)));
		tarmac = mix(tarmac,vec3(0.96,0.89,0.79),paint * marker * junction);
		tarmac = mix(tarmac,vec3(1.0,0.64,0.07),paint * yellow * junction);
		shade = mix(shade,tarmac,asphalt);
	}
	shade = mix(shade,gravel * (0.62 + dust * 0.66),channel);
	ALBEDO = desert_light(shade,mask);
	ROUGHNESS = mix(.92,.71,asphalt);
	SPECULAR = .14;
	NORMAL_MAP = mix(texture(bumps,stone_uv,1.3).rgb,rock_bump,strata);
	NORMAL_MAP_DEPTH = (.133*close + .18*strata*close) * (1. - .83*max(asphalt,plot));
}
