shader_type spatial;
render_mode cull_disabled, specular_disabled, world_vertex_coords, alpha_to_coverage;

uniform sampler2D foliage : source_color, filter_linear_mipmap, repeat_disable;
uniform bool cards = false;
uniform float dust = 0.;
uniform float reach = 500.;
varying float metres;

void vertex() {
	metres = distance(CAMERA_POSITION_WORLD, VERTEX);
	if (cards) {
		UV = INSTANCE_CUSTOM.xy + UV * INSTANCE_CUSTOM.zw;
	}
	// Positive UV2.y marks the pivot's droplets. The radius and release
	// time are per drop, the phase per nozzle. Bend the fall downwind.
	if (UV2.y > .0) {
		float t = fract(TIME * 1.07 + UV2.x + MODEL_MATRIX[3].x*.21);
		VERTEX.xz += NORMAL.xz * UV2.y * t + vec2(.34,.19) * t*t;
		VERTEX.y -= t * (.26 + 4.12*t);
		VERTEX += mat3(INV_VIEW_MATRIX) * vec3(UV,0.) * (1.-smoothstep(.8,1.,t));
		NORMAL = vec3(0.,1.,0.);
	} else if (UV2.x > .001 && metres < 130.) {
		// Offsets in metres, after the instance transform. The root stays still.
		// One long wave crosses the farm under a slower swell in wind strength.
		float phase = dot(VERTEX.xz, vec2(.091, .048));
		float gust = sin(phase - TIME * 1.18) * (.74 + .26 * sin(.44 * TIME));
		float free_end = UV2.x * (1. - smoothstep(48., 130., metres));
		VERTEX += free_end * gust * vec3(.14, -.023, .082);
	}
}

void fragment() {
	vec4 texel = texture(foliage, UV);
	// Retain coverage as fronds become subpixel, and soften cut edges with
	// MSAA where available. At the horizon dissolve the silhouette in place
	// instead of scaling geometry, swapping meshes or fading entire cells.
	float threshold = mix(.47, .32, smoothstep(12., 98., metres));
	float fade = smoothstep(reach * .71, reach, metres);
	if (fade > .0) {
		float noise = fract(52.982 * fract(dot(FRAGCOORD.xy, vec2(.06711, .00584))));
		if (noise < fade) {
			discard;
		}
	}
	ALPHA = texel.a;
	ALPHA_SCISSOR_THRESHOLD = threshold;
	ALPHA_ANTIALIASING_EDGE = .16;
	ALPHA_TEXTURE_COORDINATE = UV * 1024.;
	// Both sides of each folded leaf share the same sky-facing normal.
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
	vec3 leaf = texel.rgb * COLOR.rgb;
	float green = smoothstep(.0, .05, leaf.g - leaf.r);
	ALBEDO = mix(leaf, vec3(1.06,.96,.74) * leaf.g, dust * green);
	ROUGHNESS = .93;
}
