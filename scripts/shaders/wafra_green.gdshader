shader_type spatial;
render_mode cull_disabled, specular_disabled;
uniform sampler2D foliage : filter_linear_mipmap, repeat_disable;
uniform float cover_limit = 0.;
varying float metres;

void vertex() {
	vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.)).xyz;
	metres = distance(CAMERA_POSITION_WORLD, world);
	float scale = 1.;
	if (cover_limit > 0.) {
		UV = INSTANCE_CUSTOM.xy + UV * INSTANCE_CUSTOM.zw;
		// Shrink small plants into the terrain before their cell disappears.
		scale = 1. - smoothstep(cover_limit * .67, cover_limit, metres);
		VERTEX *= scale;
	}
	float free_end = UV2.x * scale * (1. - smoothstep(62., 160., metres));
	if (free_end > .001) {
		float breeze = sin(dot(world.xz, vec2(.117, .059)) - TIME * 1.92);
		float ripple = sin(dot(world.xz, vec2(.44, -.61)) - TIME * 3.8);
		vec3 wind = vec3(.19*breeze + .08*ripple, .058*ripple, .14*breeze);
		// Inverse rotation keeps all the trees bending into the same shamal.
		VERTEX += free_end * (wind * mat3(MODEL_MATRIX));
	}
}

void fragment() {
	vec4 texel = texture(foliage, UV);
	// Mip coverage softens the silhouette of the tiny pinnae in the distance.
	if (texel.a < mix(.43, .285, smoothstep(13., 130., metres))) {
		discard;
	}
	vec3 leaves = texel.rgb * COLOR.rgb;
	// Translucent leaf backs catch a little diffuse skylight in deep shade.
	float sun = step(.001, UV2.x);
	// Both sides of each folded leaf share the same sky-facing normal.
	// Don't make a whole clump go black when the camera crosses a card.
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
	if (!OUTPUT_IS_SRGB) {
		leaves = pow(max(leaves, vec3(0.)), vec3(2.2));
	}
	ALBEDO = leaves;
	EMISSION = leaves * (sun * .23);
	ROUGHNESS = .91;
}
