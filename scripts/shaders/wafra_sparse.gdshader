shader_type spatial;
// No MSAA or wind on Low. Keep the same far-distance stipple and
// frond coverage without running screen derivatives or branch animation.
render_mode cull_disabled, specular_disabled, diffuse_lambert, vertex_lighting, world_vertex_coords;

uniform sampler2D foliage : source_color, filter_linear_mipmap, repeat_disable;
uniform float reach = 405.;
uniform float dust = 0.;
varying vec2 mask;

void vertex() {
	float m = distance(CAMERA_POSITION_WORLD, VERTEX);
	mask = vec2(mix(.47, .32, smoothstep(12., 98., m)), smoothstep(reach*.71, reach, m));
}

void fragment() {
	vec4 texel = texture(foliage, UV);
	float noise = fract(52.982 * fract(dot(FRAGCOORD.xy, vec2(.06711, .00584))));
	ALPHA = texel.a;
	ALPHA_SCISSOR_THRESHOLD = mask.y > noise ? 1.1 : mask.x;
	vec3 leaf = texel.rgb * COLOR.rgb;
	ALBEDO = mix(leaf, vec3(1.06,.96,.74) * leaf.g, dust * smoothstep(.0,.05,leaf.g-leaf.r));
	ROUGHNESS = .93;
}
