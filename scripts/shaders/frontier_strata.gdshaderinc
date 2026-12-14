// Metre-space material survey. The R/G/B channels store contact shadow,
// long-range sun occlusion and windblown mineral deposits respectively.
uniform sampler2D survey : filter_linear_mipmap, repeat_disable;
uniform sampler2D shale : filter_linear_mipmap, repeat_enable;
uniform sampler2D cliff : filter_linear_mipmap, repeat_enable;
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

// Remove the broad colour patches of the 4.76 m gravel scan, retaining
// its actual stones. A coarse mip is a cheap low-pass; fade the residual
// before it aliases at distance. The survey carries distant colour.
vec3 aggregate_sample(vec2 uv, float detail) {
	const vec3 average = vec3(.583,.453,.307);
	vec3 gravel = texture(grit,uv).rgb;
	vec3 broad = textureLod(grit,uv,6.4).rgb;
	return average + (gravel - mix(average,broad,.94)) * detail;
}

vec3 badlands(vec3 p, vec3 n, vec3 ground, float strata, float vein, out vec3 fine_normal) {
	fine_normal = vec3(.5,.5,1.);
	if (strata <= .001) { return ground; }
	// The beds dip gently south. Vary the thickness across the plateau,
	// with shallower dips in the eroded gullies, to avoid contour stripes.
	float depth = -p.y + p.x*.032 + p.z*.078 + (vein-.5)*5.3;
	vec2 dip = p.xz + p.zx * vec2(.088,-.136) + vec2(1.8,-1.4)*vein;
	vec2 w = n.xz*n.xz;
	w *= w;
	w /= max(.00001, w.x+w.y);
	vec2 east = vec2(dip.y,depth);
	vec2 south = vec2(dip.x,depth);
	vec3 layer = texture(shale,east/vec2(107.,74.)).rgb * w.x;
	layer += texture(shale,south/vec2(86.,79.) + .37).rgb * w.y;
	// Pale limestone lenses, honey-coloured sandstone, dark ferric seepage.
	float iron = smoothstep(.17,.93,layer.g + .25*(vein-.37));
	vec3 marl = vec3(.593,.472,.358) + vec3(.216,.229,.223)*layer.b;
	marl -= vec3(.059,.125,.138)*iron;
	// Gypsum stays visible in cut banks where sky access is restricted.
	marl += vec3(.033,.034,.041)*(1.-smoothstep(.1,.45,n.y));
	// Narrow joints erode faster than the face. Leave isolated scoured
	// shelves and dark slits against a sun-bleached sandstone cap.
	marl *= clamp(1. + (layer.r-.70)*4.2,.28,1.41);
	// Metre-scale photographed fissures over the broader mineral beds.
	east /= vec2(14.,11.);
	south /= vec2(16.,13.);
	float ledge = texture(cliff,east).r * w.x + texture(cliff,south).r * w.y;
	marl *= (.23 + 1.51*ledge) * (.88 + .24*vein);
	fine_normal = texture(rock_normal,w.x>w.y ? east : south,.5).xyz;
	return mix(ground,marl,strata);
}

vec3 desert_light(vec3 rgb, vec3 mask) {
	vec3 light = mix(vec3(1.),vec3(.79,.78,.76),mask.g);
	light *= 1. - mask.r*vec3(.445,.456,.472);
	vec3 shaded = rgb*light*(.81 + .22*mask.b);
	return OUTPUT_IS_SRGB ? shaded : pow(max(shaded, vec3(0.)),vec3(2.2));
}
