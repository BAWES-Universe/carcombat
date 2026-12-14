shader_type spatial;
render_mode specular_disabled, diffuse_lambert;
uniform sampler2D cliff : repeat_enable, filter_linear_mipmap;
uniform sampler2D fissure : repeat_enable, filter_linear_mipmap;
uniform sampler2D survey : filter_linear, repeat_disable;
uniform bool jal;
uniform bool lean;
varying vec3 p;
varying vec3 normal;
varying float lift;
varying flat vec4 bedding;
void vertex() {
	lift = VERTEX.y;
	// The scan includes an undercut underside. Extend only the buried
	// toes so the scan beds into the triangular talus on steep ground.
	VERTEX.y -= .24 * (1.-smoothstep(0.,.25,lift));
	p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// The scans are non-uniformly scaled. Transform the normal by inverse transpose.
	mat3 m = mat3(MODEL_MATRIX);
	vec3 scale_sq = vec3(dot(m[0],m[0]),dot(m[1],m[1]),dot(m[2],m[2]));
	normal = normalize(m * (NORMAL / max(vec3(.00001),scale_sq)));
	bedding = vec4(INSTANCE_CUSTOM.xyz, smoothstep(.04, .14, 1.-INSTANCE_CUSTOM.y));
}
void fragment() {
	vec3 w = normalize(normal);
	w *= w;
	w *= w;
	w /= max(dot(w, vec3(1.)),0.0001);
	float y = -p.y + p.x*.032 + p.z*.078;
	float face = texture(cliff,vec2(p.z,y)/9.).r*w.x + texture(cliff,vec2(p.x,y)/9.).r*w.z;
	vec3 shade = texture(survey,p.xz/3072. + .5).rgb;
	vec3 rock;
	if (jal) {
		// The northern bluffs expose horizontal layers right through
		// the embedded rubble. Carry their dip onto the scans.
		// Above the shoulder the cliff intercepts direct sunlight. Keep
		// relief on the projecting lips, then wrap back into the bank.
		NORMAL = mat3(VIEW_MATRIX) * normalize(mix(normal, bedding.xyz,
				bedding.w*(.94-.19*smoothstep(.28,1.,lift))));
		vec2 dip = p.xz + p.zx * vec2(.088,-.136) + vec2(1.8,-1.4)*shade.b;
		float depth = y + (shade.b-.5)*5.3;
		vec2 bank = vec2(dip.x,depth)/vec2(86.,79.) + .37;
		if (lean) {
			bank = vec2(dot(abs(p.xz),vec2(.01,.006)),y/74.);
		} else if (abs(bedding.x) > abs(bedding.z)) {
			bank = vec2(dip.y,depth)/vec2(107.,74.);
		}
		vec3 bed = texture(fissure,bank).rgb;
		rock = vec3(.636,.512,.381) + vec3(.207,.212,.214)*bed.b - vec3(.054,.109,.117)*bed.g;
		rock *= clamp(1.+(bed.r-.70)*3.5,.48,1.35);
		rock *= .29+1.36*(face + texture(cliff,p.xz/9.).r*w.y);
	} else {
		float cap = texture(fissure,p.xz/5.).r;
		rock = vec3(.715,.575,.411)*(.25+1.24*(face+cap*w.y))*(.70+.48*cap);
	}
	// The survey measures occlusion ON THE GROUND, including the rock.
	// Avoid applying its full shadow again on a projecting underside.
	float upper = smoothstep(.0,.48,lift);
	rock *= (.80+.20*upper) * (.90+.10*shade.b);
	float freestanding = 1.-(.24*shade.r + .16*shade.g)*(1.-.49*upper);
	float bank_shadow = 1.-.32*shade.r-.13*shade.g;
	rock *= jal ? mix(freestanding,bank_shadow,bedding.w) : freestanding;
	ALBEDO = OUTPUT_IS_SRGB ? rock : pow(max(rock,vec3(0.0)),vec3(2.2));
	ROUGHNESS = .92;
}
