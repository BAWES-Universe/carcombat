shader_type spatial;
render_mode specular_disabled;
uniform sampler2D cliff : repeat_enable, filter_linear_mipmap;
uniform sampler2D fissure : repeat_enable, filter_linear_mipmap;
uniform sampler2D survey : filter_linear, repeat_disable;
uniform bool jal;
varying vec3 p;
varying vec3 normal;
varying float lift;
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
}
void fragment() {
	vec3 w = normalize(normal);
	w *= w;
	w *= w;
	w /= max(dot(w, vec3(1.)),0.0001);
	float y = -p.y + p.x*.032 + p.z*.078;
	float face = texture(cliff,vec2(p.z,y)/9.).r*w.x + texture(cliff,vec2(p.x,y)/9.).r*w.z;
	float cap = texture(fissure,p.xz/5.).r;
	vec3 colour = jal ? vec3(.659,.519,.378) : vec3(.715,.575,.411);
	vec3 rock = colour*(.25+1.24*(face+cap*w.y))*(.70+.48*cap);
	// Sample the terrain bake, attenuating the self-shadow at the cap.
	vec3 shade = texture(survey,p.xz/3072. + .5).rgb;
	float upper = smoothstep(.17,.72,lift);
	rock *= (.57 + .43*upper) * (.77 + .23*shade.b);
	rock *= 1.-(.38*shade.r + .19*shade.g)*(1.-.63*upper);
	ALBEDO = OUTPUT_IS_SRGB ? rock : pow(max(rock,vec3(0.0)),vec3(2.2));
	ROUGHNESS = .92;
}
