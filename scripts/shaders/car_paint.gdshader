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

uniform int race_number = 27;
uniform bool pearl = false;

// Seven cut bars, printed in object space. Coordinates are in metres.
float stroke_box(vec2 p, vec2 extent, float aa) {
	vec2 d = abs(p) - extent;
	return 1.0 - smoothstep(-aa, aa, max(d.x, d.y) + max(0.0, min(d.x,d.y)+0.008));
}

float numeral(vec2 p, int digit, float aa) {
	int mask = 63;
	switch (digit) {
		case 1: mask = 6; break;
		case 2: mask = 91; break;
		case 3: mask = 79; break;
		case 4: mask = 102; break;
		case 5: mask = 109; break;
		case 6: mask = 125; break;
		case 7: mask = 7; break;
		case 8: mask = 127; break;
		case 9: mask = 111; break;
	}
	int h = abs(p.y)<0.081 ? 64 : (p.y>0.0 ? 1 : 8);
	int v = p.x>0.0 ? (p.y>0.0 ? 2 : 4) : (p.y>0.0 ? 32 : 16);
	float a = stroke_box(vec2(p.x, min(abs(p.y),abs(abs(p.y)-0.16))),vec2(0.083,0.025),aa);
	float b = stroke_box(abs(p)-vec2(0.081,0.08),vec2(0.026,0.078),aa);
	return max((mask & h)!=0 ? a : 0.0,(mask & v)!=0 ? b : 0.0);
}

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
	float aa = max(0.001, 0.55*length(fwidth(obj_pos)));
	if (stripe_width > 0.0 && n.y > 0.2) {
		float x = abs(obj_pos.x);
		float ink = smoothstep(stripe_width*0.35-aa, stripe_width*0.35+aa,x) * (1.0 - smoothstep(stripe_width-aa,stripe_width+aa,x));
		float pin = 1.0 - smoothstep(0.012-aa,0.012+aa,abs(x-stripe_width-0.042));
		base = mix(base,stripe_color.rgb,max(ink,pin));
	}
	if (abs(n.x) > 0.63 && obj_pos.y < 0.52) {
		vec2 panel = vec2(-sign(obj_pos.x)*obj_pos.z, obj_pos.y-0.126);
		panel.x -= 0.18*panel.y;
		float dirt_edge = 0.014 * (fine-0.5);
		float plate = stroke_box(panel,vec2(0.335,0.265)+dirt_edge,aa);
		float band = 1.0-smoothstep(0.052-aa,0.052+aa,abs(panel.y+0.23));
		float stripes = step(0.05,fract((obj_pos.z - 0.7*panel.y)*4.6)) * smoothstep(0.45,0.6,abs(obj_pos.z));
		base = mix(base,vec3(0.012,0.018,0.027), max(plate,band*0.91));
		base = mix(base,stripe_color.rgb,band*stripes*0.6);
		float mark = numeral(panel-vec2(sign(panel.x)*0.125,0.0), panel.x>0.0 ? race_number%10 : race_number/10,aa);
		base = mix(base,vec3(0.98,0.83,0.55),plate*mark);
	}
	// faint sun-bleach on top surfaces
	base = mix(base, base * 1.18 + vec3(0.03), clamp(n.y, 0.0, 1.0) * 0.35);
	float dust = (1.0-smoothstep(-0.3,0.15,obj_pos.y)) * dirt * (0.6 + 0.4 * fine);
	vec3 dust_col = vec3(0.62, 0.50, 0.36);

	// The Pearl finish shifts from alabaster to lagoon and violet at grazing angles.
	if (pearl) {
		float side = 1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
		base *= mix(vec3(1.0), mix(vec3(0.36, 0.92, 0.96), vec3(0.68, 0.48, 1.0),
			smoothstep(0.68, 0.96, side)), smoothstep(0.05, 0.85, side));
	}
	vec3 col = mix(base, rust, rust_mask);
	col = mix(col, dust_col, dust);
	ALBEDO = col;
	METALLIC = mix(0.55, 0.25, rust_mask);
	ROUGHNESS = mix(mix(0.18, 0.41, fine), 0.85, max(rust_mask, dust));
	NORMAL_MAP = mix(vec3(0.5, 0.5, 1.0), tri(rust_normal, obj_pos, n, tex_scale).rgb, rust_mask * 0.8 + 0.1);
	SPECULAR = 0.55;
	CLEARCOAT = (1.0 - max(rust_mask,dust)) * 0.62;
	CLEARCOAT_ROUGHNESS = 0.26;
}
