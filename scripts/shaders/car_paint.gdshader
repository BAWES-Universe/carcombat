shader_type spatial;
// Worn combat paint: base colour + metallic flake, with rust/bare-metal wear breaking through on
// object-space triplanar noise (so it sticks to the car as it moves). No UVs needed, which keeps
// the procedural Blender mesh UV-free. Works in Forward+ and Compatibility.

uniform vec4 paint_color : source_color = vec4(0.62, 0.13, 0.05, 1.0);
uniform vec4 stripe_color : source_color = vec4(0.92, 0.88, 0.80, 1.0);
uniform float stripe_width = 0.0;          // 0 = no racing stripes, else half-width in metres
uniform float wear = 0.45;                 // 0 = factory fresh, 1 = mostly rust
uniform float dirt = 0.35;                 // desert dust on lower body
uniform sampler2D rust_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D rust_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform float tex_scale = 0.9;

varying vec3 obj_pos;
varying vec3 obj_nrm;

void vertex() {
	obj_pos = VERTEX;
	obj_nrm = NORMAL;
}

vec4 tri(sampler2D t, vec3 p, vec3 n, float s) {
	vec3 w = pow(abs(n), vec3(4.0));
	w /= (w.x + w.y + w.z + 1e-4);
	return texture(t, p.zy * s) * w.x + texture(t, p.xz * s) * w.y + texture(t, p.xy * s) * w.z;
}

void fragment() {
	vec3 n = normalize(obj_nrm);
	float big = tri(noise_tex, obj_pos, n, 0.35).r;
	float fine = tri(noise_tex, obj_pos, n, 2.3).r;
	float m = big * 0.7 + fine * 0.3;
	// edges and the lower body chip first
	float low = clamp(0.25 - obj_pos.y, 0.0, 1.0);
	float rust_mask = smoothstep(1.0 - wear * 0.75, 1.05 - wear * 0.6, m + low * 0.35);
	vec3 rust = tri(rust_tex, obj_pos, n, tex_scale).rgb;

	vec3 base = paint_color.rgb;
	if (stripe_width > 0.0 && abs(obj_pos.x) < stripe_width && abs(obj_pos.x) > stripe_width * 0.35 && n.y > 0.2) {
		base = stripe_color.rgb;
	}
	// faint sun-bleach on top surfaces
	base = mix(base, base * 1.18 + vec3(0.03), clamp(n.y, 0.0, 1.0) * 0.35);
	float dust = smoothstep(0.15, -0.3, obj_pos.y) * dirt * (0.6 + 0.4 * fine);
	vec3 dust_col = vec3(0.62, 0.50, 0.36);

	vec3 col = mix(base, rust, rust_mask);
	col = mix(col, dust_col, dust);
	ALBEDO = col;
	METALLIC = mix(0.55, 0.25, rust_mask);
	ROUGHNESS = mix(mix(0.32, 0.55, fine), 0.85, max(rust_mask, dust));
	NORMAL_MAP = mix(vec3(0.5, 0.5, 1.0), tri(rust_normal, obj_pos, n, tex_scale).rgb, rust_mask * 0.8 + 0.1);
	SPECULAR = 0.55;
}
