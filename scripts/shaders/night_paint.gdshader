shader_type spatial;

// A single sheet per driver replaces the factory paint on its existing surface.
// Project in the GLB's local frame so the wrap follows detached body panels too.
uniform sampler2D wrap_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec4 foil : source_color;

varying vec3 body;
varying vec3 face;

void vertex() {
	body = VERTEX;
	face = NORMAL;
}

void fragment() {
	vec3 axis = abs(face);
	vec2 p;
	if (axis.y > max(axis.x, axis.z)) {
		// Top and deck. The wing registration reads from the chase camera.
		p = vec2(512.0, 256.0) + 220.0 * vec2(body.z, -body.x);
		// Fit the rear deck before the wing lettering (column 910).
		if (body.y < 0.75 && body.z > 1.0) {
			p.x = min(904.0, 732.0 + 140.0 * (body.z - 1.0));
		}
	} else if (axis.x > axis.z) {
		// Mirror only the placement, never the door number or KWT stencil.
		p = vec2(512.0, 720.0) - 220.0 * vec2(sign(body.x) * body.z, body.y);
		// Upper side pods sit 15 cm behind the door centre.
		if (body.y > 0.59 && abs(body.x) > 0.84) {
			p.x = 512.0 - 257.0 * sign(body.x) * (body.z - 0.15);
		}
		p.y = clamp(p.y, 518.0, 788.0);
	} else {
		p = vec2(512.0, 907.0) + 220.0 * vec2(body.x, -body.y);
		p.y = max(p.y, 802.0);
	}
	vec3 ink = texture(wrap_tex, p / 1024.0).rgb;
	float grazing = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float sheen = grazing * grazing;
	// Dyed lacquer catches the desert sun along the beltline. Keep dark
	// graphics legible under floodlights without an additive pass.
	float paper = max(ink.r, max(ink.g, ink.b));
	ALBEDO = ink * (0.68 + 0.21 * ink) + foil.rgb * 0.10 * sheen;
	METALLIC = 0.56 - 0.08 * paper;
	ROUGHNESS = 0.27 + 0.05 * paper;
	CLEARCOAT = 0.52;
	CLEARCOAT_ROUGHNESS = 0.19;
	EMISSION = ink * 0.05;
}
