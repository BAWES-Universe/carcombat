shader_type spatial;
render_mode cull_disabled;

// Material masks follow Wafra's world-metre farm survey. Only one surface
// pass covers sand, dry river gravel, crop rows and every paved lane.
uniform sampler2D grit : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D dunes : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D bumps : hint_normal, repeat_enable, filter_linear_mipmap;
varying vec3 pos;

void vertex() {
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
	float fine = texture(grit,p * 0.17).r;
	float sand = texture(dunes,p * 0.075).r;
	float dust = texture(dunes,(p * 0.009) + 0.12).r;
	float grit_mask = clamp(dust * 1.55 + fine * 0.51, 0.0, 1.0);
	vec3 dirt = mix(vec3(0.59,0.38,0.24), vec3(0.91,0.78,0.57), grit_mask);
	dirt *= (0.51 + sand * 0.48);
	float heat = length(CAMERA_POSITION_WORLD - pos);
	float close = 1.0 - smoothstep(25.0,145.0,heat);
	float aa = min(1.0, max(fwidth(road),0.015));
	float angle = 0.5 + 0.5 * sin(p.x * 0.047 - p.y * 0.157 + 12.0 * dust);
	dirt *= 0.84 + 0.17 * angle;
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
	vec3 tarmac = vec3(0.21,0.20,0.19) * (0.67 + fine) + vec3(0.045) * sand;
	vec3 gravel = vec3(0.53,0.414,0.28) * (0.58 + fine + 0.19*sand);
	float tire = stroke(road - 2.2, 0.73, 0.36) + stroke(road - 7.25, 0.73, 0.35);
	tarmac *= 0.99 - 0.17 * tire;
	float join = stroke(road - 3.86,0.022,aa) + stroke(road - 7.83,0.016,aa);
	tarmac *= 1.0 - 0.49 * join * close;
	float paint = 1.0 - smoothstep(0.0,0.7,aa);
	float marker = stroke(road - 9.4,0.145,aa) + stroke(road - 5.1,0.103,aa) * step(5.0,mod(along,9.0));
	float yellow = stroke(road - 0.24,0.103,aa);
	float junction = smoothstep(10.0,12.0,max(crossroad.x,crossroad.y));
	junction *= smoothstep(10.0,12.0,max(ringroad,min(crossroad.x,crossroad.y)));
	tarmac = mix(tarmac,vec3(0.96,0.89,0.79),paint * marker * junction);
	tarmac = mix(tarmac,vec3(1.0,0.64,0.07),paint * yellow * junction);
	float asphalt = 1.0 - smoothstep(10.0-aa,10.1+aa,road + (sand-0.5)*0.14);
	vec3 shade = mix(mix(dirt,gravel,apron),tarmac,asphalt);
	shade = mix(shade,gravel * (0.62 + dust * 0.66),channel);
	if (!OUTPUT_IS_SRGB) {
		shade = pow(max(shade, vec3(0.0)),vec3(2.2));
	}
	ALBEDO = shade;
	ROUGHNESS = mix(0.93,0.74,asphalt);
	NORMAL_MAP = texture(bumps, p * 0.145).rgb;
	NORMAL_MAP_DEPTH = close * 0.38;
}
