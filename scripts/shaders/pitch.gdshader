shader_type spatial;

// The paint and floodlight pools are in pitch metres. No floating decal planes.
uniform sampler2D concrete : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D grain : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform vec3 cyan : source_color;
uniform vec3 orange : source_color;
varying vec2 point;

void vertex() {
	point = VERTEX.xz;
}

float stroke(float d, float w, float aa) {
	return 1.0 - smoothstep(w, w + aa, abs(d));
}

void fragment() {
	vec2 p = abs(point);
	float aa = min(0.45, length(fwidth(p)) * 0.6);
	vec3 team = point.y > 0.0 ? cyan : orange;
	vec2 uv = point / 10.0;
	float grit = texture(concrete, uv).r;
	float scuff = texture(concrete, uv * 0.27).r;
	float wear = smoothstep(0.015, 0.14, grit * scuff);
	float rr = length(p);
	float box = max(p.x - 22.0, 39.0 - p.y);
	float sideline = max(max(p.x - 35.0, p.y - 56.0), (p.x+p.y-81.0)*0.707);
	float lines = max(stroke(sideline, 0.18, aa), stroke(box, 0.17, aa));
	lines = max(lines, max(stroke(p.y, 0.13, aa), stroke(rr - 13.0, 0.22, aa)));
	float pin = max(stroke(sideline + 1.0, 0.085, aa), stroke(rr - 14.0, 0.11, aa));
	float stripes = step(0.5, fract((p.x + p.y) * 0.32)) * smoothstep(0.1,0.3,sideline);
	float hatch = step(0.5, fract(p.y / 13.0));
	float mark = stroke(p.y - 50.0 + 0.55*p.x, 0.5, aa) + stroke(p.y - 53.0 + 0.55*p.x, 0.5, aa);
	mark *= 1.0 - smoothstep(6.0,6.2,p.x);
	float coat = 0.04 + 0.07 * (1.0 - smoothstep(0.0,0.4,box)) + 0.2*stripes + 0.35*mark;
	vec3 road = vec3(0.11,0.15,0.215) * (1.0 + hatch * 0.24);
	road += team * coat;
	road = mix(road,vec3(0.95),lines * (0.65 + 0.35*wear));
	float edge = exp(-0.21*abs(sideline - 2.0)) + exp(-0.12*length(vec2(max(0.0,p.x-13.0), p.y-60.0)));
	float light = exp(-0.013*dot(p-vec2(30.0,40.0),p-vec2(30.0,40.0)));
	ALBEDO = road * (0.29 + grit * 0.8 + scuff * 0.46);
	NORMAL_MAP = texture(grain, uv).rgb;
	NORMAL_MAP_DEPTH = 0.65;
	METALLIC = 0.25;
	ROUGHNESS = 0.28 + 0.45 * scuff;
	EMISSION = (team * (edge * 0.42 + pin * 0.9 + 0.45*mark) + 0.31*light) * (0.2+grit);
}
