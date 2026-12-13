shader_type spatial;
render_mode cull_disabled;
uniform sampler2D grit : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D sand : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D bumps : hint_normal, repeat_enable, filter_linear_mipmap;
uniform bool viaduct = false;
varying vec3 p;
varying float slope;

void vertex() {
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
	float dust = texture(sand,p.xz * 0.008).r;
	float grain = texture(grit,p.xz * 0.21).r;
	float ripples = texture(sand,p.xz * 0.096).r;
	vec3 dirt = mix(vec3(.66,.40,.23),vec3(.99,.83,.60), dust) * (.56+.43*ripples);
	float cut = p.y + 5.1*dust + .88*ripples + 1.43*sin(.039*p.z+.022*p.x) + 1.93*sin(.047*p.x);
	float strata = sin(1.27*cut+1.1*sin(.71*cut)) + .7*sin(.5*cut+.19*grain);
	vec3 rock = mix(vec3(.38,.21,.13),vec3(.66,.468,.31),smoothstep(-1.,1.,strata));
	rock *= .69 + .55*grain + .12*dust;
	dirt = mix(dirt,rock, smoothstep(.024,.15,slope) * .92);
	dirt = mix(dirt,vec3(.94,.89,.80)*(.65+.57*grain), smoothstep(7.,12.,-p.y));
	dirt *= .72 + .28*dust + .23*ripples;
	// Aggregate aprons under the radial villages, tyre-worn service lanes
	// and salt-crusted concrete at the southwest works. Single material pass.
	float yard = min(max(q.x,q.y),max(loop,min(axis,trail)));
	float court = 1.-smoothstep(84.,97.,yard + 5.*dust);
	float industrial = smoothstep(450.,550.,min(p.z,-p.x));
	vec2 joints = abs(mod(q+3.,6.)-3.);
	float seam = stripe(min(joints.x,joints.y),.035,.019);
	vec3 paving_mix = mix(vec3(.46,.385,.32),vec3(.69,.715,.69),industrial);
	paving_mix *= (.62+.62*grain+.16*ripples) * (1.-.43*seam*closeup);
	dirt = mix(dirt,paving_mix, court * (p.z < -450. && q.x > 400. ? .38 : .92));
	float shoulder = stripe(road-11.2, 1.3,.35);
	dirt = mix(dirt,vec3(.31,.255,.202)*(.56+grain),shoulder*.74);
	float gravel = 1. - smoothstep(9.,15.,trail + 3.*dust);
	dirt = mix(dirt,vec3(.65,.46,.29)*(.7+.62*grain),gravel);
	float tracks = stripe(trail - 2., .52,.25) + stripe(trail - 4., .52,.25);
	dirt *= 1. - .21*tracks*closeup;
	vec3 asphalt = vec3(.225,.209,.205) * (.65 + .84*grain);
	asphalt *= 1. - .16*(stripe(road - 2.3,.8,.45) + stripe(road - 7.,.8,.45));
	float along = q.x < q.y ? q.y : q.x;
	if (road == loop) { along = atan(p.z,p.x+.0001)*832.; }
	float junction = viaduct ? 1. : smoothstep(11.,13.,min(max(q.x,q.y),max(loop,axis)));
	float paint = junction * (1.-smoothstep(.0,.8,aa));
	float edge = stripe(road-9.4,.16,aa) + stripe(road-4.85,.11,aa)*step(6.,mod(along,10.));
	asphalt = mix(asphalt, vec3(.96,.89,.77),edge*paint);
	asphalt = mix(asphalt, vec3(1.,.67,.08),stripe(road-.24,.10,aa)*paint);
	float paving = 1.-smoothstep(10.-aa,10.1+aa,road+0.15*(grain-.5));
	vec3 shade = mix(dirt,asphalt,paving*(1.-smoothstep(1390.,1415.,radius)));
	if (viaduct && slope > .55) {
		shade = vec3(.64,.58,.54) * (.61 + .71*grain);
	}
	if (!OUTPUT_IS_SRGB) { shade = pow(max(shade,vec3(0.)),vec3(2.2)); }
	ALBEDO = shade;
	ROUGHNESS = .91 - .17*paving;
	NORMAL_MAP = texture(bumps,p.xz*.15).rgb;
	NORMAL_MAP_DEPTH = .46*closeup;
}
