shader_type spatial;

// The wear, crushed gravel and road paint follow the actual driving lines.
// All distances are metres so the banked berm and ramps share the same scale.
uniform sampler2D sand : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tarmac : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D sand_bumps : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 earth : source_color;
uniform vec3 seal : source_color;
uniform vec3 ochre : source_color = vec3(0.99,0.65,0.15);
uniform bool refinery;
varying vec3 world;

void vertex(){
	world = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz;
}

float line(float dist, float half_width, float blur) {
	return 1.0 - smoothstep(half_width, half_width + blur, abs(dist));
}

void fragment(){
	vec2 p = world.xz;
	float r = length(p);
	float aa = clamp(length(fwidth(p)) * 0.42, 0.015, 1.0);
	vec2 st = p * 0.135;
	vec3 grain = texture(sand, st).rgb;
	float dust = texture(sand, p * 0.023).r;
	float rock = texture(tarmac, p * 0.101).r;
	float grit = texture(tarmac, p * 0.039).r;
	if (OUTPUT_IS_SRGB) {
		grain *= grain;
		dust *= dust;
		rock *= rock;
		grit *= grit;
	}
	float rubble = dust + grit;
	float angle = atan(p.y, p.x + 0.0001);
	float road = r - (refinery ? 62.0 : 68.0);
	float axle = min(abs(p.x), abs(p.y));
	float dist = min(abs(road),axle);
	float paint = 0.0;
	float wet = 0.0;
	float stain = 0.0;
	float edge = 0.0;
	if(refinery){
		float pit = length(abs(p) - vec2(7.778));
		float tower = length(vec2(abs(p.x)-66.0,p.y));
		float near_oil = min(pit, tower);
		// Sand mixed with pools of leaking oil around each valve.
		wet = (1.0-smoothstep(1.0,3.0,near_oil - 6.0 * (rubble - 0.32))) * smoothstep(0.18,0.41,rock + dust);
		stain = 1.0 - smoothstep(2.0,7.5,near_oil - 3.0*(rubble-0.4));
		float chevron = step(0.42,fract((p.x+p.y)*1.8));
		paint = max(line(near_oil-4.7,0.09,aa),line(near_oil-5.17,0.24,aa)*chevron);
		paint = max(paint,line(r-80.0,0.19,aa));
		paint = max(paint,line(r-90.0,0.62,aa) * step(0.45,fract(angle * 43.608 + world.y * 0.6)));
		edge = smoothstep(81.0,91.0,r);
	} else {
		// Almost buried ring road, cross streets and a broken centre marking.
		paint = line(road,0.055,aa)*step(0.48,fract(angle*10.8225));
		paint = max(paint, line(abs(road)-3.7,0.08,aa));
		paint *= smoothstep(3.5,4.7,axle);
		paint = max(paint,line(axle-3.7,0.065,aa)*(1.0-smoothstep(4.0,5.0,abs(road))));
		stain = 1.0-smoothstep(1.5,6.0,length(abs(p)-vec2(14.0,20.0)));
	}
	float track = 0.0;
	for (int i=0;i<2;i++){
		float tread = abs(dist - 1.08 - float(i)*1.83 + 0.09*sin(r*0.31+p.x*0.4));
		track += line(tread,0.16,0.36+aa) + 0.36*line(tread - 0.34,0.03,0.06+aa);
	}
	float bed = 1.0 - smoothstep(3.33,5.05,dist+1.8*(rubble-0.6));
	float scuff = smoothstep(0.19,0.53,rock+grit);
	float seal_amount = bed * (refinery ? 0.36 : 0.86) * scuff;
	vec3 dry = (OUTPUT_IS_SRGB ? earth*earth : earth) * mix(vec3(grain.r),grain,0.36) * (0.8 + dust + grit*0.4);
	vec3 tar = (OUTPUT_IS_SRGB ? seal*seal : seal) * (0.05 + 0.8*rock+0.18*dust);
	vec3 base = mix(dry,tar,seal_amount);
	base *= (1.0-0.32*track) * (1.0-0.61*stain) * (1.0-0.32*edge);
	base = mix(base,ochre,0.9 * paint * scuff);
	ALBEDO = mix(base,vec3(0.028,0.018,0.015),wet*0.91);
	ROUGHNESS = mix(0.95-0.16*track,0.19,wet);
	METALLIC = wet*0.34;
	// ArenaKit's heightfield doesn't require tangent data.
	vec2 bump = texture(sand_bumps,st).xy - 0.5;
	NORMAL = normalize(NORMAL + mat3(VIEW_MATRIX) * vec3(bump.x,0.0,-bump.y)*(0.73-0.6*wet));
}
