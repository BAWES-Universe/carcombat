// Metre-space material survey. The R/G/B channels store contact shadow,
// long-range sun occlusion and windblown mineral deposits respectively.
uniform sampler2D survey : filter_linear_mipmap, repeat_disable;
uniform sampler2D shale : filter_linear_mipmap, repeat_enable;
uniform sampler2D cliff : filter_linear_mipmap, repeat_enable;
uniform sampler2D stone : filter_linear_mipmap, repeat_enable;
uniform sampler2D rock_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D hardpan : filter_linear_mipmap, repeat_enable;
uniform sampler2D road_surface : filter_linear_mipmap, repeat_enable;
uniform sampler2D grit : filter_linear_mipmap, repeat_enable;
uniform sampler2D sand : filter_linear_mipmap, repeat_enable;
uniform sampler2D bumps : hint_normal, filter_linear_mipmap, repeat_enable;
varying vec3 terrain_normal;

vec2 dunes(vec2 v, float mineral) {
	return v + sin(v*.079 + v.yx*vec2(.067,-.025) + mineral*5.)*3.1;
}

vec3 badlands(vec3 p, vec3 n, vec3 ground, float strata, float grain, float vein, out vec3 fine_normal) {
	fine_normal = vec3(.5,.5,1.);
	if (strata <= .001) { return ground; }
	float band = p.y + 1.34*sin(p.x*.044+p.z*.027) + .8*sin(.061*p.z) + 1.6*vein;
	vec2 fault = p.xz + .61 * sin(p.xz*.16+p.zx*.093 + vec2(1.2,2.2)*vein);
	float joint = texture(stone,fault*.063).r;
	float fold = band + 2.6*joint + 2.61*sin(p.x*.091+p.z*.081) + .74*grain;
	float shelf = sin(fold*.41 + .24*sin(fold*2.1)) + .33*sin(fold*1.8);
	float bed = smoothstep(-.8,.53,shelf);
	// Use the scans for relief and value only. In particular the upper
	// beds share the outcrops' ochre, even on the shaded wall of a cut.
	vec3 w = abs(n)*vec3(1.,.34,1.);
	w *= w*w;
	w /= max(.00001,dot(w,vec3(1.)));
	vec2 along_x = vec2(fault.y,-band) * vec2(.061,.103);
	vec2 along_z = vec2(fault.x,-band) * vec2(.061,.103);
	float ledge = texture(cliff,along_x).r * w.x + texture(cliff,along_z).r * w.z + joint*w.y;
	vec3 split = texture(shale,along_x*vec2(.298,.234)).rgb * w.x;
	split += texture(shale,along_z*vec2(.298,.234)).rgb * w.z;
	split += vec3(.88,.5,.5)*w.y;
	vec3 marl = mix(vec3(.482,.366,.274),vec3(.642,.532,.416),bed);
	marl *= (.39+1.20*ledge) * (.68+.53*joint+.13*vein);
	// Deep vertical joints and thinner seams undercut the larger beds.
	float groove = smoothstep(.17,.75,split.r*.55 + split.b*.81 + split.g*.32 - .38);
	float relief = clamp(1. + 1.66*(split.r-.94) + .88*(split.b-.5) + .44*(split.g-.5),.28,1.23);
	marl *= relief * (.62 + .4*groove);
	marl *= .76 + .26*smoothstep(.23,.45,abs(sin(fold*2.64+1.8*split.g)) + (joint-.42)*2.);
	fine_normal = texture(rock_normal,mix(along_x,along_z,step(w.x,w.z)),.5).xyz;
	return mix(ground,marl,strata);
}

vec3 desert_light(vec3 rgb, vec3 mask) {
	vec3 light = mix(vec3(1.),vec3(.79,.78,.76),mask.g);
	light *= 1. - mask.r*vec3(.49,.51,.54);
	vec3 shaded = rgb*light*(.81 + .22*mask.b);
	return OUTPUT_IS_SRGB ? shaded : pow(max(shaded, vec3(0.)),vec3(2.2));
}
