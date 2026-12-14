// The survey stores contact, directional shade and mineral/weathering masks.
// All texture channels are read as data. Convert to renderer colour space once.
uniform sampler2D survey : filter_linear_mipmap, repeat_disable;
uniform sampler2D roots : hint_default_black, filter_linear_mipmap, repeat_disable;
uniform sampler2D shale : filter_linear_mipmap, repeat_enable;
uniform sampler2D cliff : filter_linear_mipmap, repeat_enable;
uniform sampler2D stone : filter_linear_mipmap, repeat_enable;
uniform sampler2D rock_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D hardpan : filter_linear_mipmap, repeat_enable;
uniform sampler2D road_surface : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grit : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D sand : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D bumps : hint_normal, filter_linear_mipmap, repeat_enable;
varying vec3 terrain_normal;

// A warped field for the windblown ripples. Keep tarmac and grit in
// survey space. Diagonal drift and the metre-scale crosswind prevent a
// regular lattice from emerging at grazing angles and on skyline flats.
vec2 dunes(vec2 v, float mineral) {
	vec2 drift = sin(v*.079 + v.yx*vec2(.067,-.025) + mineral*5.);
	drift += .21*sin(v.yx*.48 + drift*2.);
	return v + drift*3.8;
}

vec3 badlands(vec3 p, vec3 n, vec3 ground, float strata, float grain, float vein, out vec3 fine_normal) {
	vec2 xz = p.xz;
	float band = p.y + 1.34*sin(p.x*.044+p.z*.027) + .8*sin(.061*p.z) + 1.6*vein + .42*grain;
	vec2 fault = xz + .81 * sin(xz*.16+xz.yx*.093 + vec2(1.2,2.2)*vein);
	vec3 joint = texture(stone,fault*.063).rgb;
	float fold = band + 1.62*joint.g + 2.61*sin(p.x*.091+p.z*.081);
	float shelf = sin(fold*.41 + .24*sin(fold*2.1)) + .33*sin(fold*1.8);
	float bed = smoothstep(-.8,.53,shelf);
	// Warped vertical projection keeps seams along bedding planes instead
	// of stretching a photograph down the 70 m cuts.
	vec3 w = pow(abs(n)*vec3(1.,.51,1.),vec3(3.0));
	w /= max(.00001,dot(w,vec3(1.)));
	vec2 along_x = vec2(fault.y,-band) * vec2(.061,.103);
	vec2 along_z = vec2(fault.x,-band) * vec2(.061,.103);
	vec3 ledge = texture(cliff,along_x).rgb * w.x + texture(cliff,along_z).rgb * w.z;
	float erosion = smoothstep(.21,.67,joint.g*.64 + .45*vein);
	ledge += joint * w.y;
	ledge *= mix(vec3(.73,.85,.92), vec3(.88,1.17,1.38),bed);
	ledge *= .41 + .63*joint.r + .42*erosion;
	vec3 marl = mix(vec3(.44,.3,.24),vec3(.92,.73,.55), smoothstep(.15,.85,ledge.r));
	ledge = mix(ledge,marl,.10);
	// Cut the cap into alternating dark joints and sunlit overhangs.
	vec2 cut = vec2(dot(fault,vec2(.81,.56)) + 2.*joint.r, -fold);
	vec3 crust = texture(stone,cut*vec2(.04,.027)).rgb;
	float lip = smoothstep(.33,.66,crust.g*.66+joint.r*.47+.16*shelf);
	ledge *= .86 + .19*lip + .14*smoothstep(.26,.67, crust.g);
	// Sky occlusion, tilted faces and fractured lips are pre-integrated
	// into a tile. Sample each cliff plane to avoid a seam at 45 degrees.
	vec3 split = texture(shale,vec2(fault.y,-band)*vec2(.024,.03)).rgb * w.x;
	split += texture(shale,vec2(fault.x,-band)*vec2(.024,.03)).rgb * w.z;
	split += vec3(.88,.5,.5)*w.y;
	ledge *= (.28+.83*split.r) * (.59 + .53*split.b + .38*split.g);
	ledge *= .88 + .2*smoothstep(-.37,.21,shelf+.34*grain);
	vec2 projection = mix(along_x,along_z,step(w.x,w.z));
	fine_normal = texture(rock_normal,projection, .5).xyz;
	return mix(ground,ledge,strata);
}

vec3 desert_light(vec3 rgb, vec2 xz, vec3 mask) {
	// The engine's moving shadows cover close cars and props. The static
	// horizon holds the larger silhouettes well beyond the last cascade.
	vec3 light = mix(vec3(1.),vec3(.66,.76,.89),mask.g);
	light *= 1. - mask.r*vec3(.59,.56,.5);
	light *= .77 + .2*mask.b;
	float root = texture(roots,xz / 3072. + .5).r;
	light *= 1.0 - vec3(.62,.49,.76) * root;
	vec3 shaded = rgb*light;
	return OUTPUT_IS_SRGB ? shaded : pow(max(shaded, vec3(0.)),vec3(2.2));
}
