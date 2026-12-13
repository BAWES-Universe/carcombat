shader_type spatial;
render_mode cull_disabled;
uniform sampler2D cliff : repeat_enable, filter_linear_mipmap;
uniform sampler2D fissure : repeat_enable, filter_linear_mipmap;
uniform bool jal;
uniform bool chips = false;
varying vec3 p;
varying vec3 normal;
varying float lift;
void vertex() {
	if (chips) {
		float d = distance(CAMERA_POSITION_WORLD, MODEL_MATRIX[3].xyz);
		VERTEX *= 1. - smoothstep(108., 222., d);
	}
	p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// These meshes have non-uniform scales, especially the embedded
	// flakes. Keep the normal perpendicular after instancing.
	mat3 m = mat3(MODEL_MATRIX);
	vec3 scale_sq = vec3(dot(m[0],m[0]),dot(m[1],m[1]),dot(m[2],m[2]));
	normal = normalize(m * (NORMAL / max(vec3(.00001),scale_sq)));
	lift = VERTEX.y;
}
void fragment() {
	vec3 w = pow(abs(normalize(normal)), vec3(4.0));
	w /= max(dot(w, vec3(1.)),0.0001);
	float y = -p.y + .6*sin(p.x*.118 + p.z*.076) + .43*sin(p.z*.3);
	vec3 face = texture(cliff,vec2(p.z,y)/9.).rgb*w.x + texture(cliff,vec2(p.x,y)/9.).rgb*w.z;
	vec3 cap = texture(fissure,p.xz/5.).rgb;
	vec3 tint = jal ? vec3(1.24,1.26,1.34) : vec3(1.18,1.48,1.64);
	vec3 rock = (face * tint + cap * w.y * vec3(1.45,1.31,1.2)) * (.78 + .5 * cap.g);
	rock = mix(rock,vec3(.76,.6,.43) * (.58 + cap.r),.33*smoothstep(.5,1.,normal.y));
	rock *= .55 + .45*smoothstep(.11,.64,lift);
	if (chips) {
		float band = p.y + 1.34*sin(p.x*.044+p.z*.027) + .8*sin(.061*p.z);
		vec3 rind = mix(vec3(.395,.265,.175),vec3(.651,.526,.39),.5+.5*sin(.44*band));
		rock = mix(rock*.77,rind,.61) * (.63+.39*smoothstep(.52,.81,lift));
	}
	ALBEDO = OUTPUT_IS_SRGB ? rock : pow(max(rock,vec3(0.0)),vec3(2.2));
	ROUGHNESS = .92;
}
